import SwiftUI

struct WatchRecordingView: View {
  @ObservedObject var recorder: WatchAudioRecorder
  @ObservedObject var sync: WatchRecordingSync
  @Environment(\.scenePhase) private var scenePhase
  @State private var showingSync = false
  @State private var confirmingEnd = false
  private let accent = Color(red: 125.0 / 255, green: 220.0 / 255, blue: 242.0 / 255)
  private let muted = Color(red: 173.0 / 255, green: 179.0 / 255, blue: 198.0 / 255)

  var body: some View {
    ViewThatFits(in: .vertical) {
      screen
      ScrollView { screen }
    }
    .padding(.horizontal, 9)
    .padding(.bottom, 12)
    .ignoresSafeArea(.container, edges: .bottom)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(red: 9.0 / 255, green: 10.0 / 255, blue: 18.0 / 255).ignoresSafeArea())
    .onChange(of: scenePhase, initial: true) { previous, phase in
      switch phase {
      case .active:
        recorder.noteRecordingScene("active")
        if previous != phase { sync.flush() }
      case .inactive:
        recorder.noteRecordingScene("inactive")
      case .background:
        recorder.noteRecordingScene("background")
      @unknown default:
        recorder.noteRecordingScene("unknown")
      }
    }
    .onChange(of: recorder.isRecording) { _, recording in
      if !recording { confirmingEnd = false }
    }
    .task(id: recorder.feedback) {
      guard let notice = recorder.feedback else { return }
      confirmingEnd = false
      showingSync = false
      try? await Task.sleep(for: .milliseconds(notice.contains("已保存") ? 1600 : 2800))
      if !Task.isCancelled { recorder.feedback = nil }
    }
  }

  @ViewBuilder private var screen: some View {
    if let feedback = recorder.feedback {
      VStack(spacing: 12) {
        Image(systemName: feedback == "已保存" ? "checkmark" : "exclamationmark")
          .font(.system(size: 20, weight: .semibold))
          .foregroundStyle(Color(red: 170.0 / 255, green: 160.0 / 255, blue: 1))
          .frame(width: 40, height: 40)
          .background(Color(red: 29.0 / 255, green: 27.0 / 255, blue: 55.0 / 255), in: Circle())
          .accessibilityHidden(true)
        Text(feedback).font(.headline).multilineTextAlignment(.center)
      }
      .padding(.vertical, 12)
      .accessibilityElement(children: .combine)
    } else if confirmingEnd && recorder.isRecording {
      VStack(spacing: 7) {
        Text("结束这段录音？").font(.headline).padding(.bottom, 5)
        pill("保存并结束", primary: true) { recorder.finish() }
        pill("继续录音") { confirmingEnd = false }
      }
    } else if showingSync {
      syncScreen
    } else if recorder.isRecording {
      recordingScreen
    } else {
      standbyScreen
    }
  }

  private var standbyScreen: some View {
    stage {
      Button {
        Task { await recorder.start() }
      } label: {
        VStack(spacing: 3) {
          WatchWaveform(level: nil).frame(width: 60, height: 53)
          Text("开始录音").font(.system(size: 16, weight: .semibold))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
      }
      .buttonStyle(.plain)
      .disabled(recorder.starting || !sync.canRecord)
      .onAppear { sync.flush() }
      .padding(.top, 16)
    } footer: {
      if !sync.canRecord {
        Text("请连接已登录 PhoneAgent 的 iPhone")
          .font(.system(size: 11))
          .foregroundStyle(muted)
      }
      Button {
        showingSync = true
        sync.refresh()
      } label: {
        HStack(spacing: 4) {
          Text("同步状态").foregroundStyle(accent)
          Text(sync.pendingCount > 0 ? "\(sync.pendingCount) 条待同步" : connection)
            .foregroundStyle(muted)
          Image(systemName: "chevron.right")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(accent)
        }
        .font(.system(size: 11))
        .padding(9)
      }
      .buttonStyle(.plain)
    }
  }

  private var recordingScreen: some View {
    stage {
      VStack(spacing: 6) {
        HStack(spacing: 4) {
          Circle().fill(accent)
            .frame(width: 5, height: 5).accessibilityHidden(true)
          Text("正在录音")
            .font(.system(size: 10, weight: .medium))
        }
        Text(String(format: "%02d:%02d", recorder.elapsed / 60, recorder.elapsed % 60))
          .font(.system(size: 35, weight: .semibold))
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.7)
        WatchWaveform(level: recorder.power).frame(width: 78, height: 22)
        pill("结束录音", primary: true) { confirmingEnd = true }
      }
    } footer: {
      Button(sync.pendingCount == 0 ? "同步状态" : "同步状态 · \(sync.pendingCount)") {
        showingSync = true
        sync.refresh()
      }
      .buttonStyle(.plain)
      .font(.caption2)
      .foregroundStyle(accent)
      .padding(.vertical, 6)
    }
  }

  private var syncScreen: some View {
    stage {
      VStack(spacing: 5) {
        Text("录音同步").font(.system(size: 14, weight: .semibold))
        HStack(alignment: .firstTextBaseline, spacing: 4) {
          Text("\(sync.pendingCount)").font(.system(size: 27, weight: .semibold)).monospacedDigit()
          Text("条待同步").font(.system(size: 10)).foregroundStyle(muted)
        }
        VStack(spacing: 2) {
          Text(sync.connecting ? "正在连接手机…" : connection)
          Text(syncMessage)
        }
        .font(.system(size: 10))
        .foregroundStyle(muted)
        .multilineTextAlignment(.center)
        if sync.pendingCount > 0 {
          pill(sync.connecting ? "正在连接…" : sync.sending ? "正在同步…" : "立即同步", primary: true) {
            sync.manualSync()
          }
          .disabled(sync.connecting || sync.sending)
        }
      }
    } footer: {
      Button(recorder.isRecording ? "返回录音" : "返回待机") { showingSync = false }
        .buttonStyle(.plain)
        .font(.system(size: 11))
        .foregroundStyle(accent)
        .padding(.vertical, 6)
    }
  }

  private func stage<Content: View, Footer: View>(
    @ViewBuilder content: () -> Content,
    @ViewBuilder footer: () -> Footer
  ) -> some View {
    VStack(spacing: 0) {
      Spacer(minLength: 0)
      content()
      Spacer(minLength: 7)
      footer()
    }
  }

  private var connection: String { sync.reachable ? "手机已连接" : "手机未连接" }

  private var syncMessage: String {
    if sync.pendingCount == 0 { return "所有录音已传到手机" }
    if sync.sending { return "正在同步…" }
    if sync.connectionFailed { return "连接失败，录音已保留" }
    if sync.failed { return "同步失败，录音已保留" }
    return "录音已保存在手表"
  }

  private func pill(_ label: String, primary: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(label).font(.system(size: 14, weight: .semibold))
        .frame(maxWidth: 136, minHeight: 33)
        .background {
          Capsule().fill(
            primary
              ? LinearGradient(colors: [
                  Color(red: 0.32, green: 0.25, blue: 0.73),
                  Color(red: 0.09, green: 0.34, blue: 0.58),
                ], startPoint: .leading, endPoint: .trailing)
              : LinearGradient(colors: [
                  Color(red: 0.10, green: 0.11, blue: 0.18),
                  Color(red: 0.10, green: 0.11, blue: 0.18),
                ], startPoint: .leading, endPoint: .trailing)
          )
        }
    }
    .buttonStyle(.plain)
  }
}

private struct WatchWaveform: View {
  let level: Float?
  private let bars: [CGFloat] = [45, 80, 205, 315, 205, 80, 45]

  var body: some View {
    GeometryReader { geometry in
      HStack(spacing: level == nil ? 4 : 2.5) {
        ForEach(0..<(level == nil ? bars.count : 17), id: \.self) { index in
          Capsule()
            .fill(LinearGradient(colors: [
              Color(red: 0.46, green: 0.38, blue: 0.99),
              Color(red: 0.11, green: 0.83, blue: 1),
            ], startPoint: .top, endPoint: .bottom))
            .frame(
              width: level == nil ? 5 : 2,
              height: geometry.size.height * fraction(index)
            )
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .accessibilityHidden(true)
  }

  private func fraction(_ index: Int) -> CGFloat {
    guard let level else { return bars[index] / 315 }
    let strength = CGFloat(max(0.16, min(1, (level + 60) / 60)))
    return max(0.15, (1 - CGFloat(abs(8 - index)) / 11) * strength)
  }
}
