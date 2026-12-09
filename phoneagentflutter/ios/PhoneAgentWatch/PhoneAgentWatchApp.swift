import SwiftUI

@main
@MainActor
struct PhoneAgentWatchApp: App {
  @StateObject private var sync: WatchRecordingSync
  @StateObject private var recorder: WatchAudioRecorder

  init() {
    let connection = WatchRecordingSync()
    _sync = StateObject(wrappedValue: connection)
    _recorder = StateObject(wrappedValue: WatchAudioRecorder(sync: connection))
  }

  var body: some Scene {
    let connection = sync
    WindowGroup {
      WatchRecordingView(recorder: recorder, sync: connection)
    }
    .backgroundTask(.watchConnectivity) {
      await connection.finishBackgroundSync()
    }
  }
}
