import Flutter
import Foundation
import WatchConnectivity

private struct WatchSyncManifest {
  let request: String
  let owner: String
  let ids: Set<String>

  init?(_ response: [String: Any]) {
    guard let request = response[WatchRecordingEnvelope.syncRequestIDKey] as? String,
      let owner = response[WatchRecordingEnvelope.ownerKey] as? String,
      let ids = response[WatchRecordingEnvelope.syncRecordingIDsKey] as? [String],
      ids.allSatisfy({ UUID(uuidString: $0) != nil }) else { return nil }
    self.request = request
    self.owner = owner
    self.ids = Set(ids.map { $0.uppercased() })
  }
}

private struct WatchSyncBatch: Codable {
  var id = UUID().uuidString
  let owner: String
  let continuity: String?
  let existing: Set<String>
  var expected: Set<String>?
  var received: Set<String> = []
  var failed: Set<String> = []
  var phase = "connecting"
  var updatedAtMs: Int64?
  var emptyNoticeEligible: Bool?
  var foregroundTransfer: Bool?
  var responseTimedOut: Bool?

  var status: [String: Any] {
    let confirmed = expected.map { received.intersection($0) } ?? []
    let added = confirmed.subtracting(existing).count
    let remaining = expected.map { $0.subtracting(confirmed).count }
    let state: String
    if remaining == 0 { state = added == 0 ? "empty" : "complete" }
    else if let expected, !failed.intersection(expected).subtracting(confirmed).isEmpty { state = "failed" }
    else { state = phase }
    var result: [String: Any] = [
      "phase": state, "received": added, "id": id, "updatedAtMs": updatedAtMs ?? 0,
    ]
    if let remaining { result["total"] = added + remaining }
    if state == "empty" { result["emptyNoticeEligible"] = emptyNoticeEligible == true }
    if state == "transferring" { result["foregroundTransfer"] = foregroundTransfer == true }
    if responseTimedOut == true { result["responseTimedOut"] = true }
    return result
  }
}

/// Process-owned receiver. WCSession can deliver a temporary file before a
/// Flutter engine or a feature page is ready.
final class WatchRecordingChannel: NSObject, WCSessionDelegate, FlutterStreamHandler {
  static let shared = WatchRecordingChannel()
  private static let name = "com.chaken.phoneagent/watch-recordings"
  private let callObserver = HabitCallObserver()
  private let inbox = WatchRecordingInbox()
  private let playback = WatchHabitPlayer()
  private let queue = DispatchQueue(label: "phoneagent.watch-recording.inbox")
  private static let identityKey = "phoneagent.watch-recording.identity.v2"
  private static let pendingIdentityKey = "phoneagent.watch-recording.pending-background-identity"
  private var identity = UserDefaults.standard.dictionary(forKey: identityKey) ?? [:]
  private var owner: String { identity[WatchRecordingEnvelope.ownerKey] as? String ?? "" }
  private var continuity: String? { identity[WatchRecordingEnvelope.continuityKey] as? String }
  private var closedBindings: [String: Int64] {
    identity[WatchRecordingEnvelope.closedBindingsKey] as? [String: Int64] ?? [:]
  }
  private var bindingReady = false
  private var pendingBackgroundIdentityRequest = UserDefaults.standard.string(
    forKey: WatchRecordingChannel.pendingIdentityKey
  ) {
    didSet {
      UserDefaults.standard.set(pendingBackgroundIdentityRequest, forKey: Self.pendingIdentityKey)
    }
  }
  private static let batchKey = "phoneagent.watch-recording.sync-batch.v1"
  private var syncBatch: WatchSyncBatch? = {
    guard let data = UserDefaults.standard.data(forKey: WatchRecordingChannel.batchKey),
      var batch = try? JSONDecoder().decode(WatchSyncBatch.self, from: data) else { return nil }
    if batch.phase == "connecting" || batch.phase == "transferring" { batch.phase = "waiting" }
    batch.emptyNoticeEligible = nil
    batch.foregroundTransfer = nil
    batch.responseTimedOut = nil
    return batch
  }()
  private var syncResponseDeadline: DispatchTime?
  private var syncIdleTimer: DispatchWorkItem?
  private var realtimeRequestInFlight: String?
  private var events: FlutterEventSink?

  func start() {
    callObserver.start()
    guard WCSession.isSupported() else { return }
    WCSession.default.delegate = self
    WCSession.default.activate()
  }

  func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: Self.name, binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { [weak self] call, reply in
      self?.handle(call, reply: reply)
    }
    FlutterEventChannel(name: Self.name + "/arrivals", binaryMessenger: registrar.messenger())
      .setStreamHandler(self)
  }

  private func handle(_ call: FlutterMethodCall, reply: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    let requested = arguments["owner"] as? String ?? ""
    queue.async {
      do {
        if call.method == "bindOwner" {
          let next = WatchRecordingEnvelope.validOwner(requested) ? requested : ""
          let needsRetry = !self.bindingReady || next != self.owner
          if next != self.owner || self.continuity == nil {
            if next != self.owner, WatchRecordingEnvelope.validOwner(self.owner), let previous = self.continuity {
              var bindings = self.closedBindings
              bindings[previous] = Int64(Date().timeIntervalSince1970 * 1000)
              self.identity[WatchRecordingEnvelope.closedBindingsKey] = bindings
            }
            self.identity[WatchRecordingEnvelope.ownerKey] = next
            self.identity[WatchRecordingEnvelope.continuityKey] = UUID().uuidString
            UserDefaults.standard.set(self.identity, forKey: Self.identityKey)
          }
          self.bindingReady = true
          self.callObserver.bind(owner: self.owner)
          self.publishOwner()
          self.replyToBackgroundIdentityRequest(using: WCSession.default)
          self.drainDeferredFiles(using: WCSession.default)
          if needsRetry { self.notifyWatchToRetry() }
          DispatchQueue.main.async {
            self.playback.clearUnless(owner: requested)
            reply(nil)
          }
          return
        }
        guard self.bindingReady, requested == self.owner, WatchRecordingEnvelope.validOwner(requested) else {
          throw CocoaError(.fileReadNoPermission)
        }
        let result: Any?
        switch call.method {
        case "load":
          var library = try self.inbox.load(owner: requested)
          let connection = self.watchConnectionState
          library["watchConnection"] = connection
          if connection != "checking" {
            library["watchConnected"] = connection == "connected"
          }
          if connection == "disconnected" { self.invalidateEmptyNotice() }
          if let batch = self.currentSyncBatch { library["watchSync"] = batch.status }
          result = library
        case "callWindows":
          guard let start = arguments["startedAtMs"] as? Int, (1...4_000_000_000_000).contains(start),
            let duration = arguments["durationMs"] as? Int, (1...3_600_000).contains(duration)
          else { throw CocoaError(.fileReadCorruptFile) }
          result = self.callObserver.ranges(owner: requested, start: start, duration: duration)
        case "screeningState":
          result = try self.inbox.screeningState(owner: requested)
        case "saveScreeningState":
          guard let value = arguments["state"] as? String else { throw CocoaError(.fileWriteUnknown) }
          try self.inbox.saveScreeningState(value, owner: requested)
          result = nil
        case "retentionDays":
          result = try self.inbox.retentionDays(owner: requested)
        case "saveRetentionDays":
          guard let days = arguments["days"] as? Int else { throw CocoaError(.fileWriteUnknown) }
          try self.inbox.saveRetentionDays(days, owner: requested)
          result = nil
        case "clearOriginal":
          guard let id = (arguments["id"] as? String).flatMap(UUID.init(uuidString:)),
            let digest = arguments["digest"] as? String, WatchRecordingEnvelope.validOwner(digest)
          else { throw CocoaError(.fileWriteUnknown) }
          let released = try self.inbox.clearOriginal(owner: requested, id: id, digest: digest)
          DispatchQueue.main.async {
            if released > 0 { self.playback.clearRecording(owner: requested, id: id) }
            reply(released)
          }
          return
        case "saveState":
          guard let value = arguments["state"] as? String else { throw CocoaError(.fileWriteUnknown) }
          try self.inbox.saveState(value, owner: requested)
          result = nil
        case "preparePlayback":
          guard let id = (arguments["id"] as? String).flatMap(UUID.init(uuidString:)),
            let token = arguments["token"] as? String,
            let start = arguments["start"] as? Int, let end = arguments["end"] as? Int
          else { throw CocoaError(.fileReadUnknown) }
          let (url, duration) = try self.inbox.playable(owner: requested, id: id)
          guard start >= 0, start < end, end <= duration else {
            throw CocoaError(.fileReadCorruptFile)
          }
          let autoplay = arguments["autoplay"] as? Bool ?? false
          DispatchQueue.main.async {
            self.playback.prepare(url: url, owner: requested, token: token, startMs: start, endMs: end, autoplay: autoplay)
            reply(nil)
          }
          return
        case "playback":
          guard let op = arguments["op"] as? String, let token = arguments["token"] as? String else {
            throw CocoaError(.fileReadUnknown)
          }
          let offset = arguments["offset"] as? Int
          DispatchQueue.main.async {
            if op == "release" {
              self.playback.release(token: token)
              reply(nil)
            } else {
              reply(self.playback.command(op, token: token, offset: offset))
            }
          }
          return
        case "previewTone":
          guard let token = arguments["token"] as? String,
            let line = arguments["text"] as? String, !line.isEmpty, line.count <= 160,
            let tone = arguments["tone"] as? Int, (0...2).contains(tone)
          else { throw CocoaError(.fileReadUnknown) }
          DispatchQueue.main.async {
            self.playback.preview(owner: requested, token: token, text: line, tone: tone)
            reply(nil)
          }
          return
        case "sync":
          self.requestSync(owner: requested, reply: reply)
          return
        default:
          result = FlutterMethodNotImplemented
        }
        DispatchQueue.main.async { reply(result) }
      } catch {
        DispatchQueue.main.async {
          reply(FlutterError(code: "watch_recording", message: "录音暂不可用", details: nil))
        }
      }
    }
  }

  private var watchConnectionState: String {
    guard WCSession.isSupported() else { return "unavailable" }
    let session = WCSession.default
    guard session.activationState == .activated else { return "checking" }
    guard session.isPaired else { return "unpaired" }
    guard session.isWatchAppInstalled else { return "missingApp" }
    return session.isReachable ? "connected" : "disconnected"
  }

  private func publishWatchState() {
    let owner = self.owner
    DispatchQueue.main.async { self.events?(owner) }
  }

  private var currentSyncBatch: WatchSyncBatch? {
    guard let batch = syncBatch, batch.owner == owner, batch.continuity == continuity else { return nil }
    return batch
  }

  private func publishSyncBatch(_ input: WatchSyncBatch) {
    var batch = input
    let previous = currentSyncBatch
    if let previous, NSDictionary(dictionary: previous.status).isEqual(to: batch.status) {
      batch.updatedAtMs = previous.updatedAtMs
    } else {
      batch.updatedAtMs = Int64(Date().timeIntervalSince1970 * 1000)
    }
    syncBatch = batch
    UserDefaults.standard.set(try? JSONEncoder().encode(batch), forKey: Self.batchKey)
    let owner = batch.owner
    DispatchQueue.main.async { self.events?(owner) }
    let phase = batch.status["phase"] as? String
    if previous?.id == batch.id, previous?.status["phase"] as? String == phase,
      phase != "transferring" || previous?.received == batch.received { return }
    syncIdleTimer?.cancel()
    let deadline: DispatchTime
    switch phase {
    case "connecting":
      guard let syncResponseDeadline else { return }
      deadline = syncResponseDeadline
    case "transferring":
      deadline = .now() + .seconds(45)
    default: return
    }
    let timeout = DispatchWorkItem { [weak self] in
      guard let self, var current = self.currentSyncBatch, current.id == batch.id else { return }
      current.phase = "waiting"
      current.emptyNoticeEligible = nil
      current.foregroundTransfer = nil
      if phase == "connecting" { current.responseTimedOut = true }
      self.syncResponseDeadline = nil
      self.publishSyncBatch(current)
      if current.expected == nil {
        self.enqueueSyncRequest(self.syncMessage(for: current), using: WCSession.default)
      }
    }
    syncIdleTimer = timeout
    queue.asyncAfter(deadline: deadline, execute: timeout)
  }

  private func savedRecordingIDs(owner: String) -> Set<String> {
    let rows = (try? inbox.load(owner: owner)["recordings"]) as? [[String: Any]] ?? []
    return Set(rows.compactMap { ($0["id"] as? String)?.uppercased() })
  }

  private func invalidateEmptyNotice() {
    guard var batch = currentSyncBatch, batch.emptyNoticeEligible == true else { return }
    batch.emptyNoticeEligible = false
    syncResponseDeadline = nil
    publishSyncBatch(batch)
  }

  private func requestSync(owner: String, reply: @escaping FlutterResult) {
    syncResponseDeadline = .now() + .seconds(3)
    publishOwner()
    let previousRequest = currentSyncBatch?.id
    var batch = WatchSyncBatch(owner: owner, continuity: continuity, existing: savedRecordingIDs(owner: owner))
    let request = batch.id
    guard WCSession.isSupported() else {
      batch.phase = "unavailable"
      publishSyncBatch(batch)
      DispatchQueue.main.async { reply(["status": "disconnected", "batchId": request]) }
      return
    }
    publishSyncBatch(batch)
    let session = WCSession.default
    if let previousRequest, session.activationState == .activated {
      for transfer in session.outstandingUserInfoTransfers
        where transfer.userInfo[WatchRecordingEnvelope.syncRequestIDKey] as? String == previousRequest {
        transfer.cancel()
      }
    }
    if session.activationState != .activated {
      session.activate()
    } else {
      sendSyncRequest(batch, using: session)
    }
    DispatchQueue.main.async { reply(["status": "requested", "batchId": request]) }
  }

  private func sendSyncRequest(_ input: WatchSyncBatch, using session: WCSession) {
    var batch = input
    guard session.isPaired, session.isWatchAppInstalled else {
      batch.phase = session.isPaired ? "missingApp" : "unpaired"
      publishSyncBatch(batch)
      return
    }
    let request = batch.id
    let message = syncMessage(for: batch)
    guard session.isReachable else {
      enqueueSyncRequest(message, using: session)
      return
    }
    guard realtimeRequestInFlight != request else { return }
    realtimeRequestInFlight = request
    session.sendMessage(message, replyHandler: { response in
      let manifest = WatchSyncManifest(response)
      let receivedAt = DispatchTime.now()
      self.queue.async {
        if self.realtimeRequestInFlight == request { self.realtimeRequestInFlight = nil }
        if let manifest, manifest.request == request, manifest.owner == input.owner {
          self.applySyncManifest(
            manifest, realtimeReplyAt: receivedAt, allowsEmptyNotice: session.isReachable
          )
        } else if let current = self.currentSyncBatch, current.id == request, current.expected == nil {
          self.enqueueSyncRequest(message, using: session)
        }
      }
    }, errorHandler: { _ in
      self.queue.async {
        if self.realtimeRequestInFlight == request { self.realtimeRequestInFlight = nil }
        guard let current = self.currentSyncBatch, current.id == request, current.expected == nil else { return }
        self.enqueueSyncRequest(message, using: session)
      }
    })
  }

  private func syncMessage(for batch: WatchSyncBatch) -> [String: Any] {
    var message: [String: Any] = [
      WatchRecordingEnvelope.syncKey: true, WatchRecordingEnvelope.ownerKey: batch.owner,
      WatchRecordingEnvelope.syncRequestIDKey: batch.id,
    ]
    message[WatchRecordingEnvelope.continuityKey] = batch.continuity
    return message
  }

  private func enqueueSyncRequest(_ message: [String: Any], using session: WCSession) {
    let key = WatchRecordingEnvelope.syncRequestIDKey
    guard let request = message[key] as? String,
      session.activationState == .activated, session.isPaired, session.isWatchAppInstalled,
      !session.outstandingUserInfoTransfers.contains(where: { $0.userInfo[key] as? String == request })
    else { return }
    _ = session.transferUserInfo(message)
  }

  private func applySyncManifest(
    _ manifest: WatchSyncManifest, realtimeReplyAt: DispatchTime? = nil, allowsEmptyNotice: Bool = false
  ) {
    guard var batch = currentSyncBatch, batch.id == manifest.request,
      batch.owner == manifest.owner else { return }
    let expected = manifest.ids
    let onTime = syncResponseDeadline.map { (realtimeReplyAt ?? .now()) < $0 } ?? false
    let onTimeRealtime = onTime && realtimeReplyAt != nil
    let canShowEmptyNotice = onTimeRealtime && allowsEmptyNotice
    if onTimeRealtime && !canShowEmptyNotice {
      syncResponseDeadline = nil
    }
    if let previous = batch.expected {
      // The same request may get a background manifest before its realtime reply.
      guard canShowEmptyNotice, previous == expected, batch.emptyNoticeEligible != true else { return }
      batch.emptyNoticeEligible = true
      publishSyncBatch(batch)
      return
    }
    // An empty background reply should not displace an in-flight realtime reply.
    if expected.isEmpty && !onTimeRealtime && batch.phase == "connecting" { return }
    batch.emptyNoticeEligible = canShowEmptyNotice
    batch.foregroundTransfer = onTime
    batch.expected = expected
    batch.received.formUnion(expected.intersection(savedRecordingIDs(owner: owner)))
    batch.received.formIntersection(expected)
    batch.phase = "transferring"
    publishSyncBatch(batch)
  }

  private func recordSyncResult(_ id: String, success: Bool) {
    guard var batch = currentSyncBatch,
      batch.expected?.contains(id) ?? (batch.phase == "connecting" || batch.phase == "waiting")
    else { return }
    if success {
      guard batch.received.insert(id).inserted else { return }
      batch.failed.remove(id)
      if batch.expected != nil { batch.phase = "transferring" }
    } else if !batch.received.contains(id) {
      guard batch.failed.insert(id).inserted else { return }
    } else {
      return
    }
    publishSyncBatch(batch)
  }

  private func publishOwner() {
    guard WCSession.isSupported(), WCSession.default.activationState == .activated,
      WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return }
    verifyPairing(WCSession.default)
    if bindingReady {
      try? WCSession.default.updateApplicationContext(
        identity.filter { $0.key != WatchRecordingEnvelope.closedBindingsKey }
      )
    }
  }

  private func notifyWatchToRetry() {
    guard bindingReady, WatchRecordingEnvelope.validOwner(owner), WCSession.isSupported() else { return }
    let session = WCSession.default
    guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled,
      !session.outstandingUserInfoTransfers.contains(where: {
        $0.userInfo[WatchRecordingEnvelope.syncKey] as? Bool == true &&
          $0.userInfo[WatchRecordingEnvelope.ownerKey] as? String == owner
      })
    else { return }
    _ = session.transferUserInfo([
      WatchRecordingEnvelope.syncKey: true,
      WatchRecordingEnvelope.ownerKey: owner,
    ])
  }

  private func verifyPairing(_ session: WCSession) {
    guard let location = session.watchDirectoryURL?.path else { return }
    let defaults = UserDefaults.standard
    let key = "phoneagent.watch-recording.pairing-directory.v1"
    let previous = defaults.string(forKey: key)
    if previous != location {
      defaults.set(location, forKey: key)
      if previous != nil {
        pendingBackgroundIdentityRequest = nil
        identity[WatchRecordingEnvelope.continuityKey] = UUID().uuidString
        defaults.set(identity, forKey: Self.identityKey)
      }
    }
  }

  private func replyToBackgroundIdentityRequest(using session: WCSession) {
    guard bindingReady, session.activationState == .activated, session.isPaired,
      session.isWatchAppInstalled, let request = pendingBackgroundIdentityRequest,
      !identity.isEmpty else { return }
    let key = WatchRecordingEnvelope.backgroundIdentityReplyKey
    if !session.outstandingUserInfoTransfers.contains(where: { $0.userInfo[key] as? String == request }) {
      var reply: [String: Any] = identity
      reply[key] = request
      _ = session.transferUserInfo(reply)
    }
  }

  func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
    queue.async {
      self.publishOwner()
      self.replyToBackgroundIdentityRequest(using: session)
      self.drainDeferredFiles(using: session)
      if let batch = self.currentSyncBatch, batch.expected == nil,
        batch.phase == "connecting" || batch.phase == "waiting" {
        if state == .activated { self.sendSyncRequest(batch, using: session) }
        else if error != nil {
          var failed = batch
          failed.phase = "failed"
          self.publishSyncBatch(failed)
        }
      }
      self.notifyWatchToRetry()
      self.publishWatchState()
    }
  }

  func sessionWatchStateDidChange(_ session: WCSession) {
    queue.async {
      self.publishOwner()
      self.replyToBackgroundIdentityRequest(using: session)
      self.drainDeferredFiles(using: session)
    }
    sessionReachabilityDidChange(session)
  }

  func sessionReachabilityDidChange(_ session: WCSession) {
    let reachable = session.isReachable
    queue.async {
      if !reachable { self.invalidateEmptyNotice() }
      if session.isReachable, let batch = self.currentSyncBatch,
        batch.expected == nil, batch.phase == "waiting" || batch.phase == "connecting" {
        self.sendSyncRequest(batch, using: session)
      }
      self.publishWatchState()
    }
  }

  func sessionDidBecomeInactive(_ session: WCSession) {
    queue.async { self.publishWatchState() }
  }

  func sessionDidDeactivate(_ session: WCSession) { session.activate() }

  func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
    if let request = userInfo[WatchRecordingEnvelope.syncRequestIDKey] as? String,
      let sender = userInfo[WatchRecordingEnvelope.ownerKey] as? String {
      let manifest = WatchSyncManifest(userInfo)
      let failure = userInfo[WatchRecordingEnvelope.syncFailedIDKey] as? String
      queue.async {
        guard sender == self.owner, self.currentSyncBatch?.id == request else { return }
        if let manifest { self.applySyncManifest(manifest) }
        if let failure { self.recordSyncResult(failure, success: false) }
      }
      return
    }
    guard let request = userInfo[WatchRecordingEnvelope.backgroundIdentityRequestKey] as? String,
      UUID(uuidString: request) != nil else { return }
    queue.async {
      self.verifyPairing(session)
      self.pendingBackgroundIdentityRequest = request
      self.replyToBackgroundIdentityRequest(using: session)
    }
  }

  func session(_ session: WCSession, didFinish transfer: WCSessionUserInfoTransfer, error: Error?) {
    if error != nil, let request = transfer.userInfo[WatchRecordingEnvelope.syncRequestIDKey] as? String {
      queue.async {
        guard var batch = self.currentSyncBatch, batch.id == request, batch.expected == nil else { return }
        batch.phase = "failed"
        self.publishSyncBatch(batch)
      }
      return
    }
    guard error == nil,
      let request = transfer.userInfo[WatchRecordingEnvelope.backgroundIdentityReplyKey] as? String
    else { return }
    queue.async {
      if self.pendingBackgroundIdentityRequest == request { self.pendingBackgroundIdentityRequest = nil }
    }
  }

  func session(
    _ session: WCSession, didReceiveMessage message: [String: Any],
    replyHandler: @escaping ([String: Any]) -> Void
  ) {
    guard message[WatchRecordingEnvelope.identityRequestKey] as? Bool == true else {
      replyHandler([:])
      return
    }
    queue.async {
      self.verifyPairing(session)
      replyHandler(self.bindingReady ? self.identity : [:])
    }
  }

  func session(_ session: WCSession, didReceive file: WCSessionFile) {
    guard let data = file.metadata?["recording"] as? Data,
      let envelope = try? JSONDecoder().decode(WatchRecordingEnvelope.self, from: data),
      envelope.source == "Apple Watch" else { return }
    // WatchConnectivity deletes the temporary file when this method returns.
    queue.sync {
      verifyPairing(session)
      if bindingReady {
        receiveVerifiedFile(envelope, from: file.fileURL, using: session)
      } else {
        do {
          guard matchesLastBinding(envelope), let pairing = session.watchDirectoryURL?.path
          else { throw CocoaError(.fileReadNoPermission) }
          try inbox.deferIncoming(envelope, from: file.fileURL, pairing: pairing)
        } catch {
          sendFileRejection(error, for: envelope, using: session)
        }
      }
    }
  }

  private func drainDeferredFiles(using session: WCSession) {
    guard bindingReady, session.activationState == .activated, let pairing = session.watchDirectoryURL?.path
    else { return }
    inbox.drainDeferred(pairing: pairing) { envelope, url in
      self.receiveVerifiedFile(envelope, from: url, using: session)
    }
  }

  private func matchesLastBinding(_ envelope: WatchRecordingEnvelope) -> Bool {
    !envelope.extendsPastBindingEnd(closedBindings) &&
      envelope.owner == owner && (envelope.confirmedAtStart == true ||
        (envelope.continuity != nil && envelope.continuity == continuity))
  }

  private func receiveVerifiedFile(_ envelope: WatchRecordingEnvelope, from url: URL, using session: WCSession) {
    do {
      guard bindingReady, matchesLastBinding(envelope) else { throw CocoaError(.fileReadNoPermission) }
      _ = try inbox.receive(envelope, from: url)
      recordSyncResult(envelope.id.uuidString, success: true)
      sendFileResult(WatchRecordingEnvelope.receiptKey, for: envelope, using: session)
      DispatchQueue.main.async { self.events?(envelope.owner) }
    } catch {
      if envelope.owner == owner { recordSyncResult(envelope.id.uuidString, success: false) }
      sendFileRejection(error, for: envelope, using: session)
    }
  }

  private func sendFileRejection(_ error: Error, for envelope: WatchRecordingEnvelope, using session: WCSession) {
    let code = (error as? CocoaError)?.code
    let retryable = code == .fileWriteOutOfSpace || code == .fileWriteUnknown || code == .fileReadUnknown
    sendFileResult(WatchRecordingEnvelope.rejectionKey, for: envelope, using: session, retryable: retryable)
  }

  private func sendFileResult(
    _ key: String, for envelope: WatchRecordingEnvelope, using session: WCSession, retryable: Bool? = nil
  ) {
    guard session.activationState == .activated else { return }
    var result: [String: Any] = [key: envelope.id.uuidString, WatchRecordingEnvelope.ownerKey: envelope.owner]
    if let retryable { result[WatchRecordingEnvelope.rejectionRetryableKey] = retryable }
    _ = session.transferUserInfo(result)
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    self.events = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    events = nil
    return nil
  }
}
