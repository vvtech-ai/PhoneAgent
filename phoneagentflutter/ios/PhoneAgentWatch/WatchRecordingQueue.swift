import AVFoundation
import Foundation

struct WatchDraft: Codable {
  let id: UUID
  let startedAtMs: Int64
  let owner: String
  let continuity: String?
  let confirmedAtStart: Bool?
}

struct WatchQueuedRecording: Codable {
  var envelope: WatchRecordingEnvelope
  var confirmedAt: Date?
}

struct WatchRecordingQueue {
  static let capacity = 500 * 1024 * 1024
  private let files = FileManager.default

  private func root() throws -> URL {
    var root = try files.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
    ).appendingPathComponent("Recordings", isDirectory: true)
    try files.createDirectory(at: root, withIntermediateDirectories: true)
    var options = URLResourceValues()
    options.isExcludedFromBackup = true
    try root.setResourceValues(options)
    return root
  }

  func audio(_ id: UUID) throws -> URL {
    try root().appendingPathComponent(id.uuidString).appendingPathComponent("audio.m4a")
  }

  func begin(owner: String, continuity: String?, confirmed: Bool) throws -> WatchDraft {
    try prune()
    let root = try root()
    let folders = try files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
    let bytes = folders.reduce(0) { total, folder in
      total + ((try? WatchRecordingEnvelope.bytes(at: folder.appendingPathComponent("audio.m4a"))) ?? 0)
    }
    // A 64 kbps recording fits in 32 MiB with its container overhead.
    guard bytes + 32 * 1024 * 1024 <= Self.capacity else {
      throw CocoaError(.fileWriteOutOfSpace)
    }
    let draft = WatchDraft(id: UUID(), startedAtMs: Int64(Date().timeIntervalSince1970 * 1000), owner: owner,
      continuity: continuity, confirmedAtStart: confirmed)
    let folder = root.appendingPathComponent(draft.id.uuidString)
    try files.createDirectory(at: folder, withIntermediateDirectories: false)
    try saveDraft(draft)
    return draft
  }

  func markStarted(_ draft: WatchDraft, at time: Date = Date()) throws -> WatchDraft {
    let started = WatchDraft(
      id: draft.id, startedAtMs: Int64(time.timeIntervalSince1970 * 1000), owner: draft.owner,
      continuity: draft.continuity, confirmedAtStart: draft.confirmedAtStart
    )
    try saveDraft(started)
    return started
  }

  private func saveDraft(_ draft: WatchDraft) throws {
    let path = try audio(draft.id).deletingLastPathComponent().appendingPathComponent("draft.json")
    try JSONEncoder().encode(draft).write(to: path, options: .atomic)
  }

  @discardableResult
  func finish(_ draft: WatchDraft) throws -> TimeInterval {
    let url = try audio(draft.id)
    let size = try WatchRecordingEnvelope.bytes(at: url)
    let reader = try AVAudioFile(forReading: url)
    let seconds = Double(reader.length) / reader.fileFormat.sampleRate
    if seconds == 0 {
      try discard(draft.id)
      return 0
    }
    guard seconds.isFinite, seconds > 0,
      seconds <= Double(WatchRecordingEnvelope.maxDurationMs + 1000) / 1000,
      (1...WatchRecordingEnvelope.maxBytes).contains(size)
    else { throw CocoaError(.fileReadCorruptFile) }
    // Keep the existing container tolerance while respecting the upload duration cap.
    let durationMs = min(WatchRecordingEnvelope.maxDurationMs, max(1, Int((seconds * 1000).rounded())))
    let envelope = WatchRecordingEnvelope(
      id: draft.id, name: "Watch_\(draft.startedAtMs).m4a", startedAtMs: draft.startedAtMs,
      durationMs: durationMs, bytes: size,
      fileExtension: "m4a", source: "Apple Watch", owner: draft.owner,
      continuity: draft.continuity, confirmedAtStart: draft.confirmedAtStart,
      sha256: try WatchRecordingEnvelope.digest(at: url)
    )
    try save(WatchQueuedRecording(envelope: envelope))
    try? files.removeItem(at: url.deletingLastPathComponent().appendingPathComponent("draft.json"))
    return seconds
  }

  func recoverDrafts() {
    guard let root = try? root(), let folders = try? files.contentsOfDirectory(
      at: root, includingPropertiesForKeys: nil
    ) else { return }
    for folder in folders {
      let pending = folder.appendingPathComponent("draft.json")
      guard !files.fileExists(atPath: folder.appendingPathComponent("queue.json").path),
        let data = try? Data(contentsOf: pending), let draft = try? JSONDecoder().decode(WatchDraft.self, from: data)
      else { continue }
      _ = try? finish(draft)
    }
  }

  func list() throws -> [WatchQueuedRecording] {
    let folders = try files.contentsOfDirectory(at: root(), includingPropertiesForKeys: nil)
    return folders.compactMap {
      guard let data = try? Data(contentsOf: $0.appendingPathComponent("queue.json")) else { return nil }
      return try? JSONDecoder().decode(WatchQueuedRecording.self, from: data)
    }.sorted { $0.envelope.startedAtMs < $1.envelope.startedAtMs }
  }

  func save(_ recording: WatchQueuedRecording) throws {
    let url = try audio(recording.envelope.id).deletingLastPathComponent().appendingPathComponent("queue.json")
    try JSONEncoder().encode(recording).write(to: url, options: .atomic)
  }

  func discard(_ id: UUID) throws {
    try files.removeItem(at: audio(id).deletingLastPathComponent())
  }

  func prune() throws {
    let cutoff = Date().addingTimeInterval(-86_400)
    for recording in try list() where (recording.confirmedAt ?? .distantFuture) < cutoff {
      do {
        try discard(recording.envelope.id)
      } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
        // A parallel queue refresh may already have removed this confirmed file.
      }
    }
  }
}
