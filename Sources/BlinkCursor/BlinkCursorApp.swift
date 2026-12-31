import SwiftUI

@main
struct BlinkCursorApp: App {
    @StateObject private var model = TrackingModel()
    @StateObject private var updater = Updater()

    var body: some Scene {
        Window("BlinkCursor tracking test", id: "main") {
            VStack(spacing: 0) {
                UpdateBar(updater: updater)
                MainView(model: model).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(minWidth: 560, minHeight: 520)
            .task { await model.start() }
            .task {
                await updater.check()
                // CI passes "-installUpdate YES" to test the updater without a click.
                if UserDefaults.standard.bool(forKey: "installUpdate") { await updater.install() }
            }
        }
        .defaultSize(width: 720, height: 560)
    }
}

private struct UpdateBar: View {
    @ObservedObject var updater: Updater

    var body: some View {
        HStack {
            Text("Version \(Updater.currentVersion)").foregroundStyle(.secondary)
            Spacer()
            switch updater.state {
            case .upToDate:
                EmptyView()
            case .available(let version, _):
                Button("Update to \(version)") { Task { await updater.install() } }
                    .buttonStyle(.borderedProminent)
            case .installing:
                Text("Updating. The app will reopen.")
            case .failed(let reason):
                Text(reason).foregroundStyle(.orange)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
}

private struct MainView: View {
    @ObservedObject var model: TrackingModel

    var body: some View {
        switch model.cameraState {
        case .starting:
            Text("Waiting for the camera. Allow access if macOS asks.").padding()
        case .denied:
            VStack(spacing: 12) {
                Text("BlinkCursor needs the camera to see your eyes. Turn it on in System Settings, then reopen the app.")
                    .multilineTextAlignment(.center)
                Link("Open camera settings", destination: URL(
                    string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
            }
            .padding()
        case .failed(let reason):
            Text(reason).padding()
        case .running:
            VStack(spacing: 12) {
                CameraView(session: model.camera.session, frame: model.frame)
                HStack {
                    Text(model.frame?.face == nil ? "No face found" : "Face found")
                    Text("\(Int(model.framesPerSecond.rounded())) frames per second")
                    if let openness = model.frame?.face?.openness {
                        Text("Eyes open: \(openness.formatted(.number.precision(.fractionLength(2))))")
                    }
                }
                .monospacedDigit()
                .foregroundStyle(.secondary)
                Button("Start 40-second test") { model.startTest() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(model.frame?.face == nil)
                Text("Sit about an arm's length away, with light on your face. This test does not move your cursor.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
    }
}
