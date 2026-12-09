import AVFoundation
import Combine
import Foundation
import OSLog

@MainActor
final class WatchAudioRecorder: NSObject, ObservableObject {
  @Published private(set) var isRecording = false
  @Published private(set) var elapsed = 0
  @Published private(set) var power: Float = -60
  @Published private(set) var starting = false
  @Published var feedback: String?

  private static let segmentDuration: TimeInterval = 10 * 60
  private let sync: WatchRecordingSync
  private var identity: (owner: String, continuity: String, confirmed: Bool)?
  private var engine: AVAudioEngine?
  private var segments: WatchAudioSegments?
  private var captureID: UUID?
  private var engineObserver: NSObjectProtocol?
  private var completedDuration: TimeInterval = 0
  private var resumeTask: Task<Void, Never>?
  private var resumeDeadline: Task<Void, Never>?
  private var resumeID: UUID?
  private var awaitingSystemRecovery = false
  private var audioObservers: [NSObjectProtocol] = []
  private let recoveryLog = Logger(subsystem: "com.chaken.phoneagent.watch", category: "AudioRecovery")
  private static let recoveryLogLimit = 64
  private var capturedRecoveryEvents: [String] = []
  private var recordingScene = "unknown"
  private lazy var recoveryLogURL: URL? = (try? FileManager.default.url(
    for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true
  ))?.appendingPathComponent("watch-audio-recovery.log")

  init(sync: WatchRecordingSync) {
    self.sync = sync
    super.init()
    if let url = recoveryLogURL, let file = try? FileHandle(forReadingFrom: url) {
      defer { try? file.close() }
      if let previous = try? file.read(upToCount: 24_576) {
        capturedRecoveryEvents = String(decoding: previous, as: UTF8.self)
          .split(separator: "\n").suffix(Self.recoveryLogLimit).map(String.init)
      }
    }
    observeInterruptions()
  }

  deinit {
    for observer in audioObservers { NotificationCenter.default.removeObserver(observer) }
    if let engineObserver { NotificationCenter.default.removeObserver(engineObserver) }
    resumeTask?.cancel()
    resumeDeadline?.cancel()
  }

  func start() async {
    guard !isRecording && !starting && resumeTask == nil else { return }
    awaitingSystemRecovery = false
    identity = nil
    feedback = nil
    starting = true
    defer { starting = false }

    guard await AVAudioApplication.requestRecordPermission() else {
      feedback = "请允许麦克风权限"
      return
    }
    do {
      let (owner, continuity, confirmed) = await sync.identityForRecording()
      guard WatchRecordingEnvelope.validOwner(owner), let continuity,
        owner == sync.owner, continuity == sync.continuity
      else { throw CocoaError(.fileReadNoPermission) }
      identity = (owner, continuity, confirmed)
      completedDuration = 0
      elapsed = 0
      try startCapture()
      isRecording = true
      logRecovery("recording-started")
    } catch {
      logRecovery("capture-start-failed", error: error, step: "start-capture")
      endSession(startFailureMessage(error))
    }
  }

  func finish() {
    guard isRecording else { return }
    do {
      let duration = try saveSegment()
      logRecovery("recording-finished", duration: duration)
      endSession(completedDuration > 0 ? "已保存" : nil)
    } catch {
      logRecovery("recording-finish-failed", error: error)
      endSession("录音未能保存")
    }
  }

  private func startCapture(audioSessionActive: Bool = false) throws {
    guard let identity, identity.owner == sync.owner, identity.continuity == sync.continuity else {
      throw CocoaError(.fileReadNoPermission)
    }
    if !audioSessionActive {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.record)
      try session.setActive(true)
    }

    let engine = AVAudioEngine()
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.channelCount > 0, format.commonFormat == .pcmFormatFloat32,
      !format.isInterleaved else { throw CocoaError(.fileWriteUnknown) }
    let id = UUID()
    let segments = try WatchAudioSegments(
      store: sync.store, owner: identity.owner, continuity: identity.continuity,
      confirmed: identity.confirmed, sampleRate: format.sampleRate, segmentDuration: Self.segmentDuration
    ) { [weak self] event in
      DispatchQueue.main.async { [weak self] in self?.fileEvent(event, capture: id) }
    }

    input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, time in
      let offset = time.isHostTimeValid
        ? AVAudioTime.seconds(forHostTime: time.hostTime) - AVAudioTime.seconds(forHostTime: mach_absolute_time())
        : 0
      segments.append(buffer, capturedAt: Date().addingTimeInterval(offset))
    }
    do {
      try engine.start()
    } catch {
      input.removeTap(onBus: 0)
      _ = try? segments.finish()
      throw error
    }

    self.engine = engine
    self.segments = segments
    captureID = id
    engineObserver = NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
    ) { [weak self] _ in
      Task { @MainActor in
        guard let self, self.captureID == id, self.engine?.isRunning == false else { return }
        self.handleInterruptionBegan()
      }
    }
  }

  private func fileEvent(_ event: WatchAudioSegments.Event, capture id: UUID) {
    guard captureID == id else { return }
    guard let identity, identity.owner == sync.owner, identity.continuity == sync.continuity else {
      _ = try? saveSegment()
      endSession(nil)
      return
    }
    if let duration = event.saved {
      logRecovery("rollover-duration-saved", duration: duration)
      sync.flush()
    }
    if let meter = event.meter {
      elapsed = meter.elapsed
      power = meter.power
    }
    if let error = event.failure {
      _ = try? saveSegment()
      logRecovery("recorder-write-failed", error: error, step: "write-file")
      endSession(startFailureMessage(error))
    }
  }

  @discardableResult
  private func saveSegment() throws -> TimeInterval {
    guard let engine, let segments else { return 0 }
    captureID = nil
    self.engine = nil
    self.segments = nil
    if let engineObserver { NotificationCenter.default.removeObserver(engineObserver) }
    engineObserver = nil
    engine.stop()
    engine.inputNode.removeTap(onBus: 0)
    power = -60
    defer { sync.flush() }
    let duration = try segments.finish()
    completedDuration = duration
    elapsed = Int(duration)
    return duration
  }

  private func handleInterruptionBegan(systemReason: UInt? = nil) {
    if !isRecording, resumeID != nil {
      cancelRecovery()
      return
    }
    guard isRecording else { return }
    do {
      try saveSegment()
      isRecording = false
      awaitingSystemRecovery = true
      feedback = completedDuration > 0 ? "录音中断，已保存" : nil
      logRecovery("interrupted", systemReason: systemReason)
    } catch {
      logRecovery("interruption-save-failed")
      endSession("录音未能保存")
    }
  }

  private func handleInterruptionEnded(allowsResume: Bool) {
    guard awaitingSystemRecovery else { return }
    awaitingSystemRecovery = false
    guard allowsResume else {
      logRecovery("recovery-not-recommended")
      identity = nil
      return
    }
    logRecovery("recovery-recommended")
    let attempt = UUID()
    resumeID = attempt
    starting = true
    // Cancellation does not guarantee that an OS callback will return.
    resumeDeadline = Task { [weak self] in
      try? await Task.sleep(for: .seconds(5))
      guard !Task.isCancelled, let self, self.resumeID == attempt else { return }
      self.logRecovery("recovery-timed-out")
      self.cancelRecovery()
    }
    resumeTask = Task { [weak self] in
      await self?.startAfterInterruption(attempt: attempt)
    }
  }

  private func clearRecovery() {
    resumeID = nil
    resumeTask?.cancel()
    resumeTask = nil
    resumeDeadline?.cancel()
    resumeDeadline = nil
    starting = false
  }

  private func cancelRecovery() {
    clearRecovery()
    identity = nil
  }

  private func startAfterInterruption(attempt: UUID) async {
    guard resumeID == attempt else { return }
    let session = AVAudioSession.sharedInstance()
    guard let identity, identity.owner == sync.owner, identity.continuity == sync.continuity else {
      logRecovery("recovery-identity-unavailable")
      cancelRecovery()
      return
    }
    let (owner, continuity, confirmed) = await sync.identityForRecording()
    guard resumeID == attempt else { return }
    guard owner == identity.owner, continuity == identity.continuity,
      owner == sync.owner, continuity == sync.continuity
    else {
      logRecovery("recovery-identity-changed")
      cancelRecovery()
      return
    }
    self.identity = (owner, identity.continuity, confirmed)
    do {
      try session.setCategory(.record)
      logRecovery("activation-requested")
      let activated = try await session.activate(options: [])
      guard resumeID == attempt else {
        if activated && !starting && !isRecording { try? session.setActive(false) }
        return
      }
      guard activated else {
        logRecovery("activation-declined")
        endSession("无法开始录音")
        return
      }
    } catch {
      guard resumeID == attempt else { return }
      logRecovery("activation-failed", error: error)
      endSession(startFailureMessage(error))
      return
    }
    do {
      completedDuration = 0
      elapsed = 0
      try startCapture(audioSessionActive: true)
      feedback = nil
      isRecording = true
      clearRecovery()
      logRecovery("new-recording-started")
    } catch {
      logRecovery("new-recording-failed", error: error)
      endSession(startFailureMessage(error))
    }
  }

  func noteRecordingScene(_ scene: String) {
    guard scene != recordingScene else { return }
    recordingScene = scene
    logRecovery("scene-changed")
  }

  private func logRecovery(
    _ phase: String, error: Error? = nil, duration: TimeInterval? = nil, step: String = "-",
    systemReason: UInt? = nil
  ) {
    let status = error as NSError?
    let audioStatus = status?.domain == NSOSStatusErrorDomain ? status?.code ?? 0 : 0
    let durationMs = duration.map { Int(($0 * 1000).rounded()) } ?? -1
    let errorDomain: String
    switch status?.domain {
    case NSOSStatusErrorDomain: errorDomain = "osstatus"
    case NSCocoaErrorDomain: errorDomain = "cocoa"
    case NSPOSIXErrorDomain: errorDomain = "posix"
    case AVFoundationErrorDomain: errorDomain = "avfoundation"
    case nil: errorDomain = "-"
    default: errorDomain = "other"
    }
    let event = "phase=\(phase) step=\(step) scene=\(recordingScene) recording=\(isRecording) " +
      "elapsed_s=\(elapsed) duration_ms=\(durationMs) audio_status=\(audioStatus) " +
      "error_domain=\(errorDomain) error_code=\(status?.code ?? 0) " +
      "interruption_reason=\(systemReason.map(String.init) ?? "-")"
    recoveryLog.notice("\(event, privacy: .public)")
    guard let url = recoveryLogURL else { return }
    capturedRecoveryEvents.append("\(Date().timeIntervalSince1970) uptime=\(ProcessInfo.processInfo.systemUptime) \(event)")
    if capturedRecoveryEvents.count > Self.recoveryLogLimit { capturedRecoveryEvents.removeFirst() }
    do {
      try Data(capturedRecoveryEvents.joined(separator: "\n").utf8)
        .write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    } catch {
      recoveryLog.error("Audio recovery diagnostic file could not be written")
    }
  }

  private func endSession(_ message: String?) {
    awaitingSystemRecovery = false
    if resumeID != nil { clearRecovery() }
    identity = nil
    isRecording = false
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    feedback = message
  }

  private func startFailureMessage(_ error: Error) -> String {
    (error as? CocoaError)?.code == .fileWriteOutOfSpace ? "空间不足，请先同步录音" : "无法开始录音"
  }

  private func observeInterruptions() {
    let center = NotificationCenter.default
    let session = AVAudioSession.sharedInstance()
    if #available(watchOS 27, *) {
      audioObservers.append(center.addObserver(
        forName: AVAudioSession.didBecomeInactiveNotification, object: session, queue: .main
      ) { [weak self] notification in
        guard let context = notification.userInfo?[AVAudioSession.deactivationContextKey]
          as? AVAudioSession.DeactivationContext, context.source == .system else { return }
        let reason = context.interruptionContext?.reason.rawValue
        Task { @MainActor in self?.handleInterruptionBegan(systemReason: reason) }
      })
      audioObservers.append(center.addObserver(
        forName: AVAudioSession.resumptionRecommendationNotification, object: session, queue: .main
      ) { [weak self] notification in
        guard let context = notification.userInfo?[AVAudioSession.resumptionContextKey]
          as? AVAudioSession.ResumptionContext else { return }
        let allowsResume = context.recommendation == .shouldResume
        Task { @MainActor in self?.handleInterruptionEnded(allowsResume: allowsResume) }
      })
    } else {
      audioObservers.append(center.addObserver(
        forName: AVAudioSession.interruptionNotification, object: session, queue: .main
      ) { [weak self] notification in
        switch notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt {
        case AVAudioSession.InterruptionType.began.rawValue:
          let reason = notification.userInfo?[AVAudioSessionInterruptionReasonKey] as? UInt
          Task { @MainActor in self?.handleInterruptionBegan(systemReason: reason) }
        case AVAudioSession.InterruptionType.ended.rawValue:
          let options = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
          let allowsResume = options.map {
            AVAudioSession.InterruptionOptions(rawValue: $0).contains(.shouldResume)
          } ?? true
          Task { @MainActor in self?.handleInterruptionEnded(allowsResume: allowsResume) }
        default:
          break
        }
      })
    }
  }
}
