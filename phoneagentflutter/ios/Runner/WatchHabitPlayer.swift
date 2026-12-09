import AVFoundation

/// Owns only playback for the speaking habits screens.
final class WatchHabitPlayer {
  private var player: AVPlayer?
  private let synthesizer = AVSpeechSynthesizer()
  private var item: AVPlayerItem?
  private var endObserver: NSObjectProtocol?
  private var owner: String?
  private var token: String?
  private var startMs = 0
  private var endMs = 0

  func prepare(url: URL, owner: String, token: String, startMs: Int, endMs: Int, autoplay: Bool) {
    stop()
    self.owner = owner
    self.token = token
    self.startMs = startMs
    self.endMs = endMs
    let item = AVPlayerItem(url: url)
    item.forwardPlaybackEndTime = time(endMs)
    let player = AVPlayer(playerItem: item)
    self.item = item
    self.player = player
    endObserver = NotificationCenter.default.addObserver(
      forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
    ) { [weak self, weak item] _ in
      guard self?.item === item else { return }
      self?.player?.pause()
    }
    item.seek(to: time(startMs), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self, weak player] finished in
      DispatchQueue.main.async {
        guard finished, autoplay, self?.player === player else { return }
        player?.play()
      }
    }
  }

  func command(_ op: String, token: String, offset: Int?) -> [String: Any]? {
    guard token == self.token, let player, let item else { return nil }
    switch op {
    case "toggle":
      if player.timeControlStatus != .paused {
        player.pause()
      } else if position >= endMs - 20 {
        player.seek(to: time(startMs), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self, weak player] finished in
          DispatchQueue.main.async {
            if finished && self?.player === player { player?.play() }
          }
        }
      } else {
        player.play()
      }
    case "seek":
      if let offset {
        let target = max(startMs, min(endMs, startMs + offset))
        player.seek(to: time(target), toleranceBefore: .zero, toleranceAfter: .zero)
      }
    default: break
    }
    return [
      "positionMs": min(endMs - startMs, max(0, position - startMs)),
      "playing": player.timeControlStatus != .paused,
      "failed": item.status == .failed,
    ]
  }

  func preview(owner: String, token: String, text: String, tone: Int) {
    stop()
    self.owner = owner
    self.token = token
    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
    utterance.rate = [0.42, 0.46, 0.5][tone]
    utterance.pitchMultiplier = [0.95, 1.0, 1.12][tone]
    synthesizer.speak(utterance)
  }

  func release(token: String) {
    if token == self.token { stop() }
  }

  func clearUnless(owner: String) {
    if self.owner != owner { stop() }
  }

  func clearRecording(owner: String, id: UUID) {
    guard self.owner == owner, let audio = item?.asset as? AVURLAsset,
      audio.url.deletingLastPathComponent().lastPathComponent == id.uuidString
    else { return }
    stop()
  }

  private func stop() {
    if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    endObserver = nil
    player?.pause()
    player = nil
    item = nil
    token = nil
    owner = nil
    if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
  }

  private var position: Int {
    guard let seconds = player?.currentTime().seconds, seconds.isFinite else { return startMs }
    return Int((seconds * 1000).rounded())
  }

  private func time(_ ms: Int) -> CMTime {
    CMTime(value: Int64(ms), timescale: 1000)
  }
}
