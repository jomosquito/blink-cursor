import AVFoundation
import AppKit
import GazeCore
import SwiftUI

/// Owns the camera and runs the tracking test described in docs/PLAN.md, step 3.
@MainActor
final class TrackingModel: ObservableObject {
    enum CameraState: Equatable {
        case starting, running, denied
        case failed(String)
    }

    enum Phase {
        case idle
        case message(String)
        case dot(Vec2)
        case done(TrackingReport)
        case failed(String)
    }

    private struct TestFailure: LocalizedError {
        var errorDescription: String?
    }

    @Published private(set) var cameraState = CameraState.starting
    @Published private(set) var frame: TrackedFrame?
    @Published private(set) var framesPerSecond = 0.0
    @Published private(set) var phase = Phase.idle
    /// Where the eyes point after calibration, in points from the top left of the screen.
    @Published private(set) var gaze: Vec2?

    private(set) lazy var camera = CameraTracker { [weak self] in self?.receive($0) }

    private var recentTimes: [Double] = []
    private var recording: [TrackedFrame]?
    private var calibration: Calibration?
    private var filter = OneEuroFilter(minCutoff: 1, beta: 0.005)
    private var test: Task<Void, Never>?
    private var testWindow: NSWindow?

    func start() async {
        guard cameraState == .starting else { return }
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            cameraState = .denied
            return
        }
        do {
            try camera.start()
            cameraState = .running
        } catch {
            cameraState = .failed(error.localizedDescription)
        }
    }

    private func receive(_ frame: TrackedFrame) {
        self.frame = frame
        recording?.append(frame)
        recentTimes = recentTimes.suffix(30) + [frame.time]
        framesPerSecond = rate(of: recentTimes)
        if let calibration, let face = frame.face, let point = calibration.gaze(for: face) {
            gaze = filter.filter(point, at: frame.time)
        }
    }

    private func rate(of times: [Double]) -> Double {
        guard let first = times.first, let last = times.last, last > first else { return 0 }
        return Double(times.count - 1) / (last - first)
    }

    // MARK: Test

    func startTest() {
        guard test == nil, let screen = testWindow?.screen ?? NSApp.keyWindow?.screen ?? NSScreen.main else { return }
        calibration = nil
        gaze = nil
        showWindow(on: screen)
        test = Task {
            do {
                phase = .done(try await runTest(on: screen))
            } catch is CancellationError {
                // endTest() has already cleaned up.
                return
            } catch {
                phase = .failed(error.localizedDescription)
            }
            test = nil
        }
    }

    func endTest() {
        test?.cancel()
        test = nil
        phase = .idle
        calibration = nil
        gaze = nil
        testWindow?.close()
        testWindow = nil
    }

    private func runTest(on screen: NSScreen) async throws -> TrackingReport {
        let size = Vec2(screen.frame.width, screen.frame.height)
        let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        let centimetersPerPoint = CGDisplayScreenSize(displayID ?? CGMainDisplayID()).width / 10 / size.x

        phase = .message("Look at each dot until it moves.\nKeep your head comfortable and still.")
        try await Task.sleep(for: .seconds(3))

        var rates: [Double] = []
        var open: [Double] = []
        func look(at target: Vec2) async throws -> [FaceSample] {
            phase = .dot(target)
            try await Task.sleep(for: .seconds(0.7))
            let frames = try await record(seconds: 0.8)
            let faces = withoutBlinks(frames.compactMap(\.face))
            guard faces.count >= 5 else {
                throw TestFailure(errorDescription: "Your face was not clear enough at one of the dots. Face the camera, add light from the front, and try again.")
            }
            rates.append(rate(of: frames.map(\.time)))
            open += faces.compactMap(\.openness)
            return faces
        }

        var samples: [(face: FaceSample, target: Vec2)] = []
        for y in [0.06, 0.5, 0.94] {
            for x in [0.06, 0.5, 0.94] {
                let target = Vec2(x, y) * size
                samples += try await look(at: target).map { ($0, target) }
            }
        }
        guard let calibration = Calibration(samples: samples) else {
            throw TestFailure(errorDescription: "Calibration failed. Try again.")
        }

        // Error is measured on dots that calibration has not seen.
        var checks: [TrackingReport.Check] = []
        for place in [Vec2(0.28, 0.28), Vec2(0.72, 0.28), Vec2(0.5, 0.62), Vec2(0.28, 0.72), Vec2(0.72, 0.72)] {
            let target = place * size
            let points = try await look(at: target).compactMap(calibration.gaze)
            if let check = TrackingReport.Check(
                target: target, gaze: points, centimetersPerPoint: centimetersPerPoint
            ) { checks.append(check) }
        }

        phase = .message("Next, close both eyes when you hear a tick.\nOpen them when you hear a chime.")
        try await Task.sleep(for: .seconds(4))
        phase = .message("Close your eyes")
        NSSound(named: "Tink")?.play()
        try await Task.sleep(for: .seconds(1))
        let closed = try await record(seconds: 2).map { $0.face?.openness }
        NSSound(named: "Glass")?.play()

        guard let report = TrackingReport(
            framesPerSecond: rates.reduce(0, +) / Double(rates.count), checks: checks, open: open, closed: closed
        ) else {
            throw TestFailure(errorDescription: "The camera lost your face while your eyes were closed. Please report this result: \"face lost with eyes closed\".")
        }
        self.calibration = calibration
        filter = OneEuroFilter(minCutoff: 1, beta: 0.005)
        return report
    }

    private func record(seconds: Double) async throws -> [TrackedFrame] {
        recording = []
        defer { recording = nil }
        try await Task.sleep(for: .seconds(seconds))
        return recording ?? []
    }

    private func showWindow(on screen: NSScreen) {
        if testWindow != nil { return }
        let window = TestWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.onEscape = { [weak self] in self?.endTest() }
        // Cover the menu bar and Dock so dots can use the whole screen.
        window.level = .screenSaver
        let content = NSHostingView(rootView: TestView(model: self))
        content.safeAreaRegions = []
        window.contentView = content
        window.setFrame(screen.frame, display: true)
        window.makeKeyAndOrderFront(nil)
        testWindow = window
    }
}

/// Covers the whole screen, so Escape must always work, whichever view has focus.
private final class TestWindow: NSWindow {
    var onEscape: (() -> Void)?

    /// Borderless windows refuse keyboard focus by default.
    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        let escapeKey: UInt16 = 53
        if event.type == .keyDown, event.keyCode == escapeKey {
            onEscape?()
        } else {
            super.sendEvent(event)
        }
    }
}
