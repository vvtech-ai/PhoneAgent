import AVFoundation
import Foundation

final class WatchRecordingInbox {
  private let files = FileManager.default

  private func inboxDirectory(_ name: String) throws -> URL {
    let base = try files.url(
      for: .applicationSupportDirectory, in: .userDomainMask,
      appropriateFor: nil, create: true
    ).appendingPathComponent("WatchRecordingInbox")
    var folder = base.appendingPathComponent(name, isDirectory: true)
    try files.createDirectory(at: folder, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try folder.setResourceValues(values)
    return folder
  }

  func folder(owner: String) throws -> URL {
    guard WatchRecordingEnvelope.validOwner(owner) else { throw CocoaError(.fileReadNoPermission) }
    return try inboxDirectory(owner)
  }

  func deferIncoming(_ envelope: WatchRecordingEnvelope, from url: URL, pairing: String) throws {
    guard envelope.valid, try WatchRecordingEnvelope.bytes(at: url) == envelope.bytes else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let parent = try inboxDirectory("_pending")
    let target = parent.appendingPathComponent(envelope.id.uuidString, isDirectory: true)
    if files.fileExists(atPath: target.path) { return }
    let children = try files.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)
    let used = children.reduce(0) { size, folder in
      size + ((try? readEnvelope(in: folder).bytes) ?? 0)
    }
    guard used + envelope.bytes <= 500 * 1024 * 1024 else { throw CocoaError(.fileWriteOutOfSpace) }
    try storeIncoming(envelope, from: url, at: target, pairing: pairing)
  }

  func drainDeferred(pairing: String, receive: (WatchRecordingEnvelope, URL) -> Void) {
    guard let parent = try? inboxDirectory("_pending"),
      let children = try? files.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)
    else { return }
    for folder in children {
      if let envelope = try? readEnvelope(in: folder),
        (try? String(contentsOf: folder.appendingPathComponent("pairing"), encoding: .utf8)) == pairing {
        receive(envelope, folder.appendingPathComponent(envelope.audioName))
      }
      try? files.removeItem(at: folder)
    }
  }

  func load(owner: String) throws -> [String: Any] {
    let folder = try folder(owner: owner)
    let children = try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    let rows = children.compactMap { url -> [String: Any]? in
      guard UUID(uuidString: url.lastPathComponent) != nil,
        let envelope = try? readEnvelope(in: url), envelope.owner == owner
      else { return nil }
      let audio = url.appendingPathComponent(envelope.audioName)
      if (try? WatchRecordingEnvelope.bytes(at: audio)) == envelope.bytes {
        return row(envelope, folder: url, bytes: envelope.bytes)
      }
      guard !files.fileExists(atPath: audio.path),
        let receipt = try? String(contentsOf: cleanupReceipt(in: url), encoding: .utf8),
        WatchRecordingEnvelope.validOwner(receipt)
      else { return nil }
      return row(envelope, folder: url, bytes: 0)
    }
    let stateURL = folder.appendingPathComponent("state.json")
    let state = files.fileExists(atPath: stateURL.path)
      ? try String(contentsOf: stateURL, encoding: .utf8) : "{}"
    return ["recordings": rows, "state": state]
  }

  func saveState(_ value: String, owner: String) throws {
    try Data(value.utf8).write(to: folder(owner: owner).appendingPathComponent("state.json"), options: .atomic)
  }

  func screeningState(owner: String) throws -> String {
    let url = try folder(owner: owner).appendingPathComponent("screening.json")
    return files.fileExists(atPath: url.path) ? try String(contentsOf: url, encoding: .utf8) : "{}"
  }

  func saveScreeningState(_ value: String, owner: String) throws {
    let url = try folder(owner: owner).appendingPathComponent("screening.json")
    try Data(value.utf8).write(to: url, options: .atomic)
  }

  func retentionDays(owner: String) throws -> Int {
    let url = try folder(owner: owner).appendingPathComponent("retention.json")
    guard files.fileExists(atPath: url.path) else { return 0 }
    let days = try JSONDecoder().decode(Int.self, from: Data(contentsOf: url))
    guard (0...3650).contains(days) else { throw CocoaError(.fileReadCorruptFile) }
    return days
  }

  func saveRetentionDays(_ days: Int, owner: String) throws {
    guard (0...3650).contains(days) else { throw CocoaError(.fileWriteUnknown) }
    let url = try folder(owner: owner).appendingPathComponent("retention.json")
    try JSONEncoder().encode(days).write(to: url, options: .atomic)
  }

  func clearOriginal(owner: String, id: UUID, digest: String) throws -> Int {
    let directory = try folder(owner: owner).appendingPathComponent(id.uuidString)
    let envelope = try readEnvelope(in: directory)
    guard envelope.owner == owner else { throw CocoaError(.fileWriteNoPermission) }
    let audio = directory.appendingPathComponent(envelope.audioName)
    let receipt = cleanupReceipt(in: directory)
    if !files.fileExists(atPath: audio.path) {
      guard try String(contentsOf: receipt, encoding: .utf8) == digest
      else { throw CocoaError(.fileReadCorruptFile) }
      return 0
    }
    guard try WatchRecordingEnvelope.bytes(at: audio) == envelope.bytes,
      try WatchRecordingEnvelope.digest(at: audio) == digest
    else { throw CocoaError(.fileReadCorruptFile) }
    // Retain the identity needed to acknowledge an in-flight duplicate after cleanup.
    try Data(digest.utf8).write(to: receipt, options: .atomic)
    try files.removeItem(at: audio)
    return envelope.bytes
  }

  func playable(owner: String, id: UUID) throws -> (URL, Int) {
    let directory = try folder(owner: owner).appendingPathComponent(id.uuidString)
    let envelope = try readEnvelope(in: directory)
    guard envelope.owner == owner else { throw CocoaError(.fileReadNoPermission) }
    let audio = directory.appendingPathComponent(envelope.audioName)
    guard try WatchRecordingEnvelope.bytes(at: audio) == envelope.bytes
    else { throw CocoaError(.fileReadCorruptFile) }
    return (audio, envelope.durationMs)
  }

  func receive(_ envelope: WatchRecordingEnvelope, from url: URL) throws -> [String: Any] {
    guard envelope.valid, try WatchRecordingEnvelope.bytes(at: url) == envelope.bytes else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let digest = try WatchRecordingEnvelope.digest(at: url)
    guard envelope.sha256 == nil || envelope.sha256 == digest else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let parent = try folder(owner: envelope.owner)
    let target = parent.appendingPathComponent(envelope.id.uuidString, isDirectory: true)
    if files.fileExists(atPath: target.path) {
      let existing = try readEnvelope(in: target)
      guard existing.owner == envelope.owner && existing.bytes == envelope.bytes &&
        existing.durationMs == envelope.durationMs && existing.startedAtMs == envelope.startedAtMs
      else { throw CocoaError(.fileReadCorruptFile) }
      let audio = target.appendingPathComponent(existing.audioName)
      if files.fileExists(atPath: audio.path) {
        guard try WatchRecordingEnvelope.digest(at: audio) == digest
        else { throw CocoaError(.fileReadCorruptFile) }
        return row(existing, folder: target, bytes: existing.bytes)
      }
      guard try String(contentsOf: cleanupReceipt(in: target), encoding: .utf8) == digest
      else { throw CocoaError(.fileReadCorruptFile) }
      return row(existing, folder: target, bytes: 0)
    }
    let duration = try audioDuration(url)
    guard abs(duration - envelope.durationMs) <= 1000 else {
      throw CocoaError(.fileReadCorruptFile)
    }
    try storeIncoming(envelope, from: url, at: target)
    return row(envelope, folder: target, bytes: envelope.bytes)
  }

  private func storeIncoming(
    _ envelope: WatchRecordingEnvelope, from url: URL, at target: URL, pairing: String? = nil
  ) throws {
    let staging = target.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString)", isDirectory: true)
    try files.createDirectory(at: staging, withIntermediateDirectories: false, attributes: [
      .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication,
    ])
    defer { try? files.removeItem(at: staging) }
    try files.copyItem(at: url, to: staging.appendingPathComponent(envelope.audioName))
    try JSONEncoder().encode(envelope).write(
      to: staging.appendingPathComponent("recording.json"), options: .atomic
    )
    if let pairing {
      try Data(pairing.utf8).write(to: staging.appendingPathComponent("pairing"), options: .atomic)
    }
    try files.moveItem(at: staging, to: target)
  }

  private func audioDuration(_ url: URL) throws -> Int {
    let duration = try AVAudioPlayer(contentsOf: url).duration
    guard duration.isFinite, duration > 0, duration <= 3601 else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return max(1, Int((duration * 1000).rounded()))
  }

  private func readEnvelope(in folder: URL) throws -> WatchRecordingEnvelope {
    let data = try Data(contentsOf: folder.appendingPathComponent("recording.json"))
    let envelope = try JSONDecoder().decode(WatchRecordingEnvelope.self, from: data)
    guard envelope.valid, envelope.id.uuidString == folder.lastPathComponent
    else { throw CocoaError(.fileReadCorruptFile) }
    return envelope
  }

  private func cleanupReceipt(in folder: URL) -> URL {
    folder.appendingPathComponent("original-cleaned.sha256")
  }

  private func row(_ envelope: WatchRecordingEnvelope, folder: URL, bytes: Int) -> [String: Any] {
    [
      "id": envelope.id.uuidString, "name": envelope.name,
      "path": bytes > 0 ? folder.appendingPathComponent(envelope.audioName).path : "",
      "originalBytes": bytes,
      "startedAtMs": envelope.startedAtMs, "durationMs": envelope.durationMs, "source": envelope.source,
    ]
  }
}
