import AVFoundation
import Foundation

/// Owns the file writer on a serial queue. It never starts or stops microphone capture.
final class WatchAudioSegments: @unchecked Sendable {
  struct Event {
    var saved: TimeInterval?
    var meter: (elapsed: Int, power: Float)?
    var failure: Error?
  }

  private let store: WatchRecordingQueue
  private let owner: String
  private let continuity: String
  private let confirmed: Bool
  private let format: AVAudioFormat
  private let framesPerSegment: AVAudioFramePosition
  private let emit: @Sendable (Event) -> Void
  private let queue = DispatchQueue(label: "phoneagent.watch.audio-files")
  private let slots = DispatchSemaphore(value: 16)
  private let overrunSignal = DispatchSemaphore(value: 1)
  private var current: (draft: WatchDraft, file: AVAudioFile)?
  private var framesInFile: AVAudioFramePosition = 0
  private var totalFrames: AVAudioFramePosition = 0
  private var failed = false
  private var closed = false

  init(store: WatchRecordingQueue, owner: String, continuity: String, confirmed: Bool,
    sampleRate: Double, segmentDuration: TimeInterval, emit: @escaping @Sendable (Event) -> Void
  ) throws {
    guard sampleRate.isFinite, sampleRate >= 8_000, sampleRate <= 192_000,
      let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate,
        channels: 1, interleaved: false)
    else { throw CocoaError(.fileWriteUnknown) }
    self.store = store
    self.owner = owner
    self.continuity = continuity
    self.confirmed = confirmed
    self.format = format
    self.framesPerSegment = max(1, AVAudioFramePosition((segmentDuration * sampleRate).rounded()))
    self.emit = emit
  }

  func append(_ input: AVAudioPCMBuffer, capturedAt: Date) {
    let count = input.frameLength
    guard count > 0 else { return }
    guard slots.wait(timeout: .now()) == .success else {
      guard overrunSignal.wait(timeout: .now()) == .success else { return }
      queue.async { self.fail(CocoaError(.fileWriteUnknown)) }
      return
    }
    // The tap owns its input buffer. Copy the microphone channel before returning.
    guard input.format.sampleRate == format.sampleRate, let samples = input.floatChannelData?[0],
      let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count),
      let destination = copy.floatChannelData?[0]
    else {
      slots.signal()
      queue.async { self.fail(CocoaError(.fileWriteUnknown)) }
      return
    }
    copy.frameLength = count
    destination.update(from: samples, count: Int(count))
    queue.async {
      defer { self.slots.signal() }
      guard !self.failed, !self.closed else { return }
      do {
        try self.write(copy, capturedAt: capturedAt)
      } catch {
        self.fail(error)
      }
    }
  }

  func finish() throws -> TimeInterval {
    try queue.sync {
      closed = true
      _ = try seal()
      return Double(totalFrames) / format.sampleRate
    }
  }

  private func write(_ buffer: AVAudioPCMBuffer, capturedAt: Date) throws {
    let count = Int(buffer.frameLength)
    guard let samples = buffer.floatChannelData?[0] else { throw CocoaError(.fileWriteUnknown) }
    var offset = 0
    while offset < count {
      if current == nil {
        try open(at: capturedAt.addingTimeInterval(Double(offset) / format.sampleRate))
      }
      let frames = min(count - offset, Int(framesPerSegment - framesInFile))
      try writeFrames(from: buffer, samples: samples, offset: offset, frames: frames)
      offset += frames
      framesInFile += AVAudioFramePosition(frames)
      totalFrames += AVAudioFramePosition(frames)
      if framesInFile == framesPerSegment {
        emit(Event(saved: try seal()))
      }
    }
    let peak = UnsafeBufferPointer(start: samples, count: count).reduce(Float.zero) { max($0, abs($1)) }
    let db = max(-60, 20 * log10(max(peak, 0.001)))
    emit(Event(meter: (Int(Double(totalFrames) / format.sampleRate), db)))
  }

  private func writeFrames(
    from buffer: AVAudioPCMBuffer, samples: UnsafePointer<Float>, offset: Int, frames: Int
  ) throws {
    guard let file = current?.file else { throw CocoaError(.fileWriteUnknown) }
    if offset == 0, frames == Int(buffer.frameLength) {
      try file.write(from: buffer)
      return
    }
    guard let piece = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
      let destination = piece.floatChannelData?[0] else { throw CocoaError(.fileWriteUnknown) }
    piece.frameLength = AVAudioFrameCount(frames)
    destination.update(from: samples.advanced(by: offset), count: frames)
    try file.write(from: piece)
  }

  private func open(at time: Date) throws {
    let draft = try store.begin(owner: owner, continuity: continuity, confirmed: confirmed)
    do {
      let started = try store.markStarted(draft, at: time)
      let file = try AVAudioFile(forWriting: store.audio(draft.id), settings: [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVSampleRateKey: format.sampleRate,
        AVNumberOfChannelsKey: 1,
        AVEncoderBitRateKey: 64_000,
      ], commonFormat: .pcmFormatFloat32, interleaved: false)
      current = (started, file)
    } catch {
      try? store.discard(draft.id)
      throw error
    }
  }

  private func seal() throws -> TimeInterval {
    guard let draft = current?.draft else { return 0 }
    if #available(watchOS 11.0, macOS 15.0, *) { current?.file.close() }
    // Older watchOS versions finalize the AAC container when the last writer reference is released.
    current = nil
    framesInFile = 0
    return try store.finish(draft)
  }

  private func fail(_ error: Error) {
    guard !failed, !closed else { return }
    failed = true
    emit(Event(failure: error))
  }
}
