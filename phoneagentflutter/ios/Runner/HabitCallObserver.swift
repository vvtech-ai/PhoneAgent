import CallKit
import Foundation

/// Observes system call state without owning dialing or audio. A call first seen
/// already connected has no trustworthy start boundary.
final class HabitCallObserver: NSObject, CXCallObserverDelegate {
  private struct Sample {
    let wall: Int
    let uptime: TimeInterval
    let owner: String
  }

  private struct Window: Codable {
    let startMs: Int
    let endMs: Int
    let owner: String
  }

  private let observer = CXCallObserver()
  private let queue = DispatchQueue(label: "phoneagent.habits.call-observer")
  private let storageKey = "phoneagent.habits.observed-call-windows.v1"
  private let retentionMs = 7 * 24 * 60 * 60 * 1000
  private var owner = ""
  private var seenUnconnected: Set<UUID> = []
  private var active: [UUID: Sample] = [:]
  private var windows: [Window] = []
  private var started = false

  func start() {
    queue.sync {
      guard !started else { return }
      started = true
      if let data = UserDefaults.standard.data(forKey: storageKey),
        let saved = try? JSONDecoder().decode([Window].self, from: data) {
        windows = saved.filter { $0.endMs >= now() - retentionMs }
      }
      observer.setDelegate(self, queue: queue)
    }
  }

  func bind(owner newOwner: String) {
    queue.sync {
      guard newOwner != owner else { return }
      owner = newOwner
      seenUnconnected.removeAll()
      active.removeAll()
    }
  }

  func callObserver(_ callObserver: CXCallObserver, callChanged call: CXCall) {
    let id = call.uuid
    if call.hasEnded {
      seenUnconnected.remove(id)
      guard let start = active.removeValue(forKey: id), start.owner == owner else { return }
      let end = now()
      let monotonicMs = (ProcessInfo.processInfo.systemUptime - start.uptime) * 1000
      guard end > start.wall, abs(Double(end - start.wall) - monotonicMs) < 1500
      else { return }
      windows.append(Window(startMs: start.wall, endMs: end, owner: owner))
      windows = Array(windows.filter { $0.endMs >= end - retentionMs }.suffix(512))
      if let data = try? JSONEncoder().encode(windows) {
        UserDefaults.standard.set(data, forKey: storageKey)
      }
    } else if !call.hasConnected && !owner.isEmpty {
      seenUnconnected.insert(id)
    } else if call.hasConnected && seenUnconnected.remove(id) != nil {
      active[id] = Sample(wall: now(), uptime: ProcessInfo.processInfo.systemUptime, owner: owner)
    }
  }

  func ranges(owner requested: String, start: Int, duration: Int) -> [[String: Int]] {
    queue.sync {
      let end = start + duration
      let candidates = windows.filter {
        $0.owner == requested && $0.endMs >= now() - retentionMs &&
          $0.startMs < end && $0.endMs > start
      }
      return candidates.filter { window in
        candidates.filter { $0.startMs < window.endMs && $0.endMs > window.startMs }.count == 1
      }.sorted { $0.startMs < $1.startMs }.map {
        ["startMs": max(start, $0.startMs) - start, "endMs": min(end, $0.endMs) - start]
      }
    }
  }

  private func now() -> Int {
    Int(Date().timeIntervalSince1970 * 1000)
  }
}
