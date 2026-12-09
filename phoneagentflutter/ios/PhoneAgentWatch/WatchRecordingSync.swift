import Combine
import Foundation
import WatchConnectivity

@MainActor
final class WatchRecordingSync: NSObject, ObservableObject, WCSessionDelegate {
  @Published private(set) var pendingCount = 0
  @Published private(set) var reachable = false
  @Published private(set) var sending = false
  @Published private(set) var connecting = false
  @Published private(set) var connectionFailed = false
  @Published private(set) var failed = false
  @Published private var activationFailed = false
  @Published private(set) var owner = UserDefaults.standard.string(forKey: WatchRecordingEnvelope.ownerKey) ?? ""
  private(set) var continuity = UserDefaults.standard.string(forKey: WatchRecordingEnvelope.continuityKey)
  private var checkingIdentity = false
  private var identityRequest = 0
  private var backgroundIdentityRequest = UserDefaults.standard.string(
    forKey: WatchRecordingEnvelope.backgroundIdentityRequestKey
  ) {
    didSet {
      UserDefaults.standard.set(backgroundIdentityRequest, forKey: WatchRecordingEnvelope.backgroundIdentityRequestKey)
    }
  }
  var canRecord: Bool { WatchRecordingEnvelope.validOwner(owner) && continuity != nil }
  private var closedBindings = UserDefaults.standard.dictionary(
    forKey: WatchRecordingEnvelope.closedBindingsKey
  ) as? [String: Int64] ?? [:]
  let store = WatchRecordingQueue()
  private var inFlight = Set<UUID>()
  private var retryAfter: [UUID: Date] = [:]
  private var retried = Set<UUID>()
  private var rejected = Set<UUID>()
  private var deferredSync: (id: String, owner: String, continuity: String?)?
  private var requestedSync: (id: String, ids: Set<String>)?
  private var legacyRejections = Set<UUID>()
  private var retryTask: Task<Void, Never>?
  private var identityRetryAfter = Date().addingTimeInterval(60)
  private var backgroundRetryPending = false
  private var reconnect: Task<Void, Never>?

  override init() {
    super.init()
    store.recoverDrafts()
    try? store.prune()
    if WCSession.isSupported() {
      WCSession.default.delegate = self
      WCSession.default.activate()
    }
    refresh()
  }

  func refresh() {
    pendingCount = ((try? store.list()) ?? []).filter {
      $0.confirmedAt == nil && $0.envelope.owner == owner &&
        !$0.envelope.extendsPastBindingEnd(closedBindings)
    }.count
    guard WCSession.isSupported() else { return }
    let session = WCSession.default
    reachable = session.activationState == .activated && session.isReachable
    sending = reachable && !session.outstandingFileTransfers.isEmpty
  }

  func manualSync() {
    guard WCSession.isSupported(), !connecting else { return }
    failed = false
    connectionFailed = false
    legacyRejections.removeAll()
    let session = WCSession.default
    if session.activationState != .activated {
      activationFailed = false
      session.activate()
    }
    if session.isReachable && WatchRecordingEnvelope.validOwner(owner) {
      retrySync()
      return
    }
    retrySync()
    connecting = true
    reconnect?.cancel()
    reconnect = Task { [weak self] in
      try? await Task.sleep(for: .seconds(2))
      guard !Task.isCancelled, let self else { return }
      self.connecting = false
      self.flush()
      if self.pendingCount > 0 && !self.reachable {
        self.connectionFailed = true
      }
    }
  }

  func flush(retryBackgroundIdentity: Bool = false) {
    discardRecordingsPastBindingEnd()
    refresh()
    guard WCSession.isSupported(), WCSession.default.activationState == .activated,
      !checkingIdentity else { return }
    guard WCSession.default.isReachable else {
      queueIdentityRequest(retry: retryBackgroundIdentity)
      return
    }
    checkingIdentity = true
    requestIdentity { [weak self] identity in
      guard let self else { return }
      self.checkingIdentity = false
      guard let identity else {
        self.queueIdentityRequest(retry: retryBackgroundIdentity)
        return
      }
      self.acceptVerifiedIdentity(identity.owner, continuity: identity.continuity, closed: identity.closed)
    }
  }

  func identityForRecording() async -> (owner: String, continuity: String?, confirmed: Bool) {
    let snapshot: (String, String?, Bool) = (owner, continuity, false)
    guard WCSession.isSupported(), WCSession.default.activationState == .activated,
      WCSession.default.isReachable else { return snapshot }
    return await withCheckedContinuation { completion in
      requestIdentity { [weak self] identity in
        guard let identity else {
          if let self {
            completion.resume(returning: (self.owner, self.continuity, false))
          } else {
            completion.resume(returning: snapshot)
          }
          return
        }
        self?.acceptVerifiedIdentity(identity.owner, continuity: identity.continuity, closed: identity.closed)
        completion.resume(returning: (identity.owner, identity.continuity, true))
      }
    }
  }

  private func queueIdentityRequest(retry: Bool) {
    let session = WCSession.default
    guard session.activationState == .activated, session.isCompanionAppInstalled,
      let recordings = try? store.list(),
      recordings.contains(where: {
        $0.confirmedAt == nil && $0.envelope.confirmedAtStart != nil &&
          !inFlight.contains($0.envelope.id) && canSubmit($0.envelope.id)
      })
    else { return }
    let key = WatchRecordingEnvelope.backgroundIdentityRequestKey
    if let pending = backgroundIdentityRequest {
      guard retry, !session.outstandingUserInfoTransfers.contains(where: {
        $0.userInfo[key] as? String == pending
      }) else { return }
      if Date() < identityRetryAfter {
        backgroundRetryPending = true
        scheduleRetry()
        return
      }
    }
    let request = UUID().uuidString
    backgroundRetryPending = false
    backgroundIdentityRequest = request
    identityRetryAfter = Date().addingTimeInterval(60)
    _ = session.transferUserInfo([key: request])
  }

  private func acceptVerifiedIdentity(_ owner: String, continuity: String, closed: [String: Int64]) {
    backgroundIdentityRequest = nil
    backgroundRetryPending = false
    if !closed.isEmpty {
      closedBindings.merge(closed, uniquingKeysWith: min)
      UserDefaults.standard.set(closedBindings, forKey: WatchRecordingEnvelope.closedBindingsKey)
    }
    discardRecordingsPastBindingEnd()
    applyIdentity(owner, continuity: continuity)
    flushVerified()
  }

  private func requestIdentity(
    _ completion: @escaping ((owner: String, continuity: String, closed: [String: Int64])?) -> Void
  ) {
    identityRequest += 1
    let request = identityRequest
    var pending: (((owner: String, continuity: String, closed: [String: Int64])?) -> Void)? = completion
    func complete(_ result: (owner: String, continuity: String, closed: [String: Int64])?) {
      let callback = pending
      pending = nil
      callback?(result)
    }
    Task { @MainActor in
      try? await Task.sleep(for: .seconds(3))
      complete(nil)
    }
    WCSession.default.sendMessage([WatchRecordingEnvelope.identityRequestKey: true],
      replyHandler: { reply in
        let owner = reply[WatchRecordingEnvelope.ownerKey] as? String
        let continuity = reply[WatchRecordingEnvelope.continuityKey] as? String
        let closed = reply[WatchRecordingEnvelope.closedBindingsKey] as? [String: Int64] ?? [:]
        DispatchQueue.main.async {
          if request == self.identityRequest,
            let owner, let continuity, UUID(uuidString: continuity) != nil {
            complete((owner, continuity, closed))
          } else {
            complete(nil)
          }
        }
      }, errorHandler: { _ in DispatchQueue.main.async { complete(nil) } })
  }

  private func discardRecordingsPastBindingEnd() {
    guard !closedBindings.isEmpty, let recordings = try? store.list() else { return }
    let transfers = WCSession.isSupported() && WCSession.default.activationState == .activated
      ? WCSession.default.outstandingFileTransfers : []
    for item in recordings where item.confirmedAt == nil && item.envelope.extendsPastBindingEnd(closedBindings) {
      let id = item.envelope.id
      if let url = try? store.audio(id),
        let transfer = transfers.first(where: { $0.file.fileURL.standardizedFileURL == url.standardizedFileURL }) {
        transfer.cancel()
      }
      try? store.discard(id)
      inFlight.remove(id)
      retryAfter.removeValue(forKey: id)
      retried.remove(id)
      rejected.remove(id)
      legacyRejections.remove(id)
    }
  }

  private func flushVerified() {
    refresh()
    guard WCSession.isSupported(), WCSession.default.activationState == .activated,
      WCSession.default.isCompanionAppInstalled else { return }
    let session = WCSession.default
    connectionFailed = false
    let outstanding = Set(session.outstandingFileTransfers.map { $0.file.fileURL.standardizedFileURL })
    do {
      for item in try store.list() where item.confirmedAt == nil {
        let envelope = item.envelope
        // Older queued files lack an online/offline ownership decision.
        // Their original is kept on the Watch until its ownership can be established.
        guard envelope.confirmedAtStart != nil, !envelope.extendsPastBindingEnd(closedBindings) else { continue }
        if envelope.confirmedAtStart != true &&
          (envelope.owner != owner || envelope.continuity == nil || envelope.continuity != continuity) {
          if !outstanding.contains((try store.audio(envelope.id)).standardizedFileURL) {
            try store.discard(envelope.id)
          }
          continue
        }
        guard WatchRecordingEnvelope.validOwner(owner), envelope.owner == owner,
          !inFlight.contains(envelope.id), canSubmit(envelope.id) else { continue }
        let audio = try store.audio(item.envelope.id)
        guard !outstanding.contains(audio.standardizedFileURL) else { continue }
        // The phone must still verify continuity for an offline recording at receipt.
        let data = try JSONEncoder().encode(envelope)
        if retryAfter.removeValue(forKey: envelope.id) != nil { retried.insert(envelope.id) }
        inFlight.insert(envelope.id)
        _ = session.transferFile(audio, metadata: ["recording": data])
        failed = false
      }
    } catch { failed = true }
    if !rejected.isEmpty || !legacyRejections.isEmpty { failed = true }
    refresh()
  }

  private func applyIdentity(_ value: String, continuity token: String) {
    if owner != value || continuity != token {
      requestedSync = nil
      retryAfter.removeAll()
      retried.removeAll()
      rejected.removeAll()
      legacyRejections.removeAll()
      retryTask?.cancel()
    }
    owner = WatchRecordingEnvelope.validOwner(value) ? value : ""
    continuity = token
    UserDefaults.standard.set(owner, forKey: WatchRecordingEnvelope.ownerKey)
    UserDefaults.standard.set(token, forKey: WatchRecordingEnvelope.continuityKey)
    refresh()
    replyToDeferredSync()
  }

  private func pendingRecording(_ id: UUID, owner: String) throws -> WatchQueuedRecording? {
    try store.list().first {
      $0.envelope.id == id && $0.envelope.owner == owner && $0.confirmedAt == nil
    }
  }

  private func acknowledge(_ id: UUID, owner: String) {
    do {
      guard var item = try pendingRecording(id, owner: owner) else { return }
      item.confirmedAt = Date()
      try store.save(item)
      inFlight.remove(id)
      retryAfter.removeValue(forKey: id)
      retried.remove(id)
      rejected.remove(id)
      legacyRejections.remove(id)
      try store.prune()
    } catch {
      if owner == self.owner { failed = true }
    }
    refresh()
  }

  private func retrySync() {
    retried.removeAll()
    flush(retryBackgroundIdentity: true)
  }

  private func canSubmit(_ id: UUID) -> Bool {
    guard !rejected.contains(id), !legacyRejections.contains(id) else { return false }
    guard let deadline = retryAfter[id] else { return true }
    return !retried.contains(id) && deadline <= Date()
  }

  private func waitBeforeRetrying(_ id: UUID, seconds: TimeInterval) {
    retryAfter[id] = Date().addingTimeInterval(seconds)
    scheduleRetry()
  }

  private func scheduleRetry() {
    retryTask?.cancel()
    let now = Date()
    var deadlines = retryAfter.filter { !retried.contains($0.key) && $0.value > now }.map { $0.value }
    if backgroundRetryPending { deadlines.append(max(now, identityRetryAfter)) }
    guard let deadline = deadlines.min() else { return }
    retryTask = Task { [weak self] in
      try? await Task.sleep(for: .seconds(deadline.timeIntervalSince(now)))
      guard !Task.isCancelled, let self else { return }
      if self.identityRetryAfter <= Date() { self.backgroundRetryPending = false }
      self.flush(retryBackgroundIdentity: true)
      self.scheduleRetry()
    }
  }

  func finishBackgroundSync() async {
    guard WCSession.isSupported() else { return }
    let session = WCSession.default
    let (updates, signal) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let activation = session.observe(\.activationState) { _, _ in
      DispatchQueue.main.async { signal.yield() }
    }
    let pending = session.observe(\.hasContentPending) { _, _ in
      DispatchQueue.main.async { signal.yield() }
    }
    let failure = $activationFailed.sink { _ in
      DispatchQueue.main.async { signal.yield() }
    }
    defer {
      activation.invalidate()
      pending.invalidate()
      failure.cancel()
      signal.finish()
    }

    for await _ in updates {
      if Task.isCancelled || activationFailed { return }
      if session.activationState == .activated && !session.hasContentPending { return }
    }
  }

  nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
    let didFail = error != nil
    DispatchQueue.main.async {
      self.activationFailed = didFail
      self.flush()
    }
  }

  nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
    let reachable = session.isReachable
    DispatchQueue.main.async { self.flush(retryBackgroundIdentity: reachable) }
  }

  nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
    DispatchQueue.main.async { self.flush(retryBackgroundIdentity: true) }
  }

  nonisolated func session(_ session: WCSession, didReceiveUserInfo data: [String: Any]) {
    let id = (data[WatchRecordingEnvelope.receiptKey] as? String).flatMap { UUID(uuidString: $0) }
    let callbackOwner = data[WatchRecordingEnvelope.ownerKey] as? String
    let rejection = (data[WatchRecordingEnvelope.rejectionKey] as? String).flatMap { UUID(uuidString: $0) }
    let rejectionRetryable = data[WatchRecordingEnvelope.rejectionRetryableKey] as? Bool
    let requested = data[WatchRecordingEnvelope.syncKey] as? Bool == true
    let requestedOwner = data[WatchRecordingEnvelope.ownerKey] as? String
    let request = data[WatchRecordingEnvelope.syncRequestIDKey] as? String
    let requestedContinuity = data[WatchRecordingEnvelope.continuityKey] as? String
    let identityReply = data[WatchRecordingEnvelope.backgroundIdentityReplyKey] as? String
    let replyContinuity = data[WatchRecordingEnvelope.continuityKey] as? String
    let closed = data[WatchRecordingEnvelope.closedBindingsKey] as? [String: Int64] ?? [:]
    // Keep receipt persistence ahead of the pending-content notification on the main queue.
    DispatchQueue.main.async {
      if let id, let callbackOwner { self.acknowledge(id, owner: callbackOwner) }
      if let rejection, let callbackOwner, callbackOwner == self.owner,
        (try? self.pendingRecording(rejection, owner: callbackOwner)) != nil
      {
        if rejectionRetryable == true {
          self.waitBeforeRetrying(rejection, seconds: 5)
        } else {
          self.retryAfter.removeValue(forKey: rejection)
          if rejectionRetryable == false { self.rejected.insert(rejection) }
          else { self.legacyRejections.insert(rejection) }
        }
        self.failed = true
        self.refresh()
      }
      if let identityReply, identityReply == self.backgroundIdentityRequest,
        let callbackOwner, let replyContinuity, UUID(uuidString: replyContinuity) != nil {
        self.identityRequest += 1
        self.acceptVerifiedIdentity(callbackOwner, continuity: replyContinuity, closed: closed)
      }
      if requested {
        if let request, let requestedOwner, UUID(uuidString: request) != nil {
          self.deferredSync = (request, requestedOwner, requestedContinuity)
          if !self.replyToDeferredSync() {
            self.flush(retryBackgroundIdentity: true)
          } else {
            self.retrySync()
          }
        } else if requestedOwner == self.owner {
          self.retrySync()
        } else { self.flush(retryBackgroundIdentity: true) }
      }
    }
  }

  nonisolated func session(
    _ session: WCSession, didFinish transfer: WCSessionUserInfoTransfer, error: Error?
  ) {
    guard error != nil,
      let id = transfer.userInfo[WatchRecordingEnvelope.backgroundIdentityRequestKey] as? String
    else { return }
    DispatchQueue.main.async {
      guard id == self.backgroundIdentityRequest else { return }
      self.backgroundIdentityRequest = nil
      self.failed = true
      self.refresh()
    }
  }

  nonisolated func session(
    _ session: WCSession, didReceiveMessage data: [String: Any],
    replyHandler: @escaping ([String: Any]) -> Void
  ) {
    let requested = data[WatchRecordingEnvelope.syncKey] as? Bool == true
    let requestedOwner = data[WatchRecordingEnvelope.ownerKey] as? String
    let request = data[WatchRecordingEnvelope.syncRequestIDKey] as? String
    let requestedContinuity = data[WatchRecordingEnvelope.continuityKey] as? String
    DispatchQueue.main.async {
      guard requested, let requestedOwner, requestedOwner == self.owner,
        request == nil || (requestedContinuity != nil && requestedContinuity == self.continuity),
        let response = self.syncManifest(request: request, owner: requestedOwner)
      else {
        replyHandler([:])
        return
      }
      replyHandler(response)
      self.retrySync()
    }
  }

  @discardableResult
  private func replyToDeferredSync() -> Bool {
    let session = WCSession.default
    guard let request = deferredSync, request.owner == owner, let continuity,
      request.continuity == continuity, session.activationState == .activated,
      let response = syncManifest(request: request.id, owner: request.owner)
    else { return false }
    deferredSync = nil
    _ = session.transferUserInfo(response)
    return true
  }

  private func syncManifest(request: String?, owner: String) -> [String: Any]? {
    guard WatchRecordingEnvelope.validOwner(owner), let recordings = try? store.list() else { return nil }
    let ids = Set(recordings.compactMap { item -> String? in
      let envelope = item.envelope
      guard item.confirmedAt == nil, envelope.owner == owner,
        !envelope.extendsPastBindingEnd(closedBindings),
        let confirmed = envelope.confirmedAtStart,
        confirmed || (continuity != nil && envelope.continuity == continuity)
      else { return nil }
      return envelope.id.uuidString
    })
    var result: [String: Any] = [WatchRecordingEnvelope.pendingSyncKey: !ids.isEmpty]
    if let request, UUID(uuidString: request) != nil {
      if requestedSync?.id != request { requestedSync = (request, ids) }
      result[WatchRecordingEnvelope.syncRequestIDKey] = request
      result[WatchRecordingEnvelope.syncRecordingIDsKey] = Array(requestedSync?.ids ?? ids)
      result[WatchRecordingEnvelope.ownerKey] = owner
    }
    return result
  }

  nonisolated func session(_ session: WCSession, didFinish transfer: WCSessionFileTransfer, error: Error?) {
    let data = transfer.file.metadata?["recording"] as? Data
    let envelope = data.flatMap { try? JSONDecoder().decode(WatchRecordingEnvelope.self, from: $0) }
    let didFail = error != nil
    DispatchQueue.main.async {
      if let envelope { self.inFlight.remove(envelope.id) }
      guard let envelope, envelope.owner == self.owner,
        (try? self.pendingRecording(envelope.id, owner: envelope.owner)) != nil
      else {
        self.refresh()
        return
      }
      if didFail {
        self.failed = true
        let id = envelope.id.uuidString
        let session = WCSession.default
        if let request = self.requestedSync, request.ids.contains(id),
          session.activationState == .activated {
          _ = session.transferUserInfo([
            WatchRecordingEnvelope.syncRequestIDKey: request.id,
            WatchRecordingEnvelope.syncFailedIDKey: id,
            WatchRecordingEnvelope.ownerKey: envelope.owner,
          ])
        }
      }
      if !self.rejected.contains(envelope.id), !self.legacyRejections.contains(envelope.id),
        self.retryAfter[envelope.id] == nil {
        self.waitBeforeRetrying(envelope.id, seconds: didFail ? 5 : 60)
      }
      self.refresh()
    }
  }
}
