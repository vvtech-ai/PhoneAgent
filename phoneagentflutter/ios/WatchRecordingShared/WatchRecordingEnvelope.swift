import CryptoKit
import Foundation

struct WatchRecordingEnvelope: Codable {
  static let maxBytes = 128 * 1024 * 1024
  static let maxDurationMs = 3_600_000
  static let ownerKey = "watchRecordingOwner"
  static let continuityKey = "watchRecordingContinuity"
  static let closedBindingsKey = "watchRecordingClosedBindings"
  static let identityRequestKey = "recordingIdentityRequest"
  static let backgroundIdentityRequestKey = "recordingBackgroundIdentityRequest"
  static let backgroundIdentityReplyKey = "recordingBackgroundIdentityReply"
  static let receiptKey = "recordingReceipt"
  static let rejectionKey = "recordingRejected"
  static let rejectionRetryableKey = "recordingRejectionRetryable"
  static let syncKey = "flushRecordings"
  static let syncRequestIDKey = "recordingSyncRequestID"
  static let syncRecordingIDsKey = "recordingSyncRecordingIDs"
  static let syncFailedIDKey = "recordingSyncFailedID"
  static let pendingSyncKey = "hasPendingRecordings"

  var version = 1
  let id: UUID
  let name: String
  let startedAtMs: Int64
  let durationMs: Int
  let bytes: Int
  let fileExtension: String
  let source: String
  var owner: String
  var continuity: String? = nil
  var confirmedAtStart: Bool? = nil
  var sha256: String? = nil

  static func digest(at url: URL) throws -> String {
    let file = try FileHandle(forReadingFrom: url)
    defer { try? file.close() }
    var digest = SHA256()
    while let chunk = try file.read(upToCount: 256 * 1024), !chunk.isEmpty {
      digest.update(data: chunk)
    }
    return digest.finalize().map { String(format: "%02x", $0) }.joined()
  }

  static func validOwner(_ value: String) -> Bool {
    value.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
  }

  var valid: Bool {
    version == 1 && Self.validOwner(owner) && startedAtMs > 0 &&
      (1...Self.maxDurationMs + 1000).contains(durationMs) &&
      (1...Self.maxBytes).contains(bytes) && !name.isEmpty && name.count <= 255 &&
      ["m4a", "wav", "mp3", "aac", "aiff", "aif", "caf", "mp4"].contains(fileExtension)
  }

  var audioName: String { "audio.\(fileExtension)" }

  func extendsPastBindingEnd(_ closedBindings: [String: Int64]) -> Bool {
    guard let continuity, let closedAt = closedBindings[continuity], durationMs > 0 else { return false }
    // Treat the recording interval as half-open. A file ending at the cut belongs to its original account.
    let (end, overflow) = startedAtMs.addingReportingOverflow(Int64(durationMs))
    return overflow || end > closedAt
  }

  static func bytes(at url: URL) throws -> Int {
    let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
    guard values.isRegularFile == true, let size = values.fileSize else {
      throw CocoaError(.fileReadUnknown)
    }
    return size
  }
}
