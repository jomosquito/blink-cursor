import GazeCore
import SwiftUI

/// The full-screen tracking test: dots, instructions, then results.
struct TestView: View {
    @ObservedObject var model: TrackingModel

    var body: some View {
        ZStack {
            Color(white: 0.12)
            switch model.phase {
            case .idle:
                EmptyView()
            case .message(let text):
                Text(text).font(.largeTitle).multilineTextAlignment(.center)
            case .dot(let target):
                ZStack {
                    Circle().fill(.white).frame(width: 28, height: 28)
                    Circle().fill(.red).frame(width: 8, height: 8)
                }
                .position(x: target.x, y: target.y)
            case .done(let report):
                results(report)
            case .failed(let reason):
                VStack(spacing: 20) {
                    Text(reason).font(.title2).multilineTextAlignment(.center).frame(maxWidth: 560)
                    buttons(copying: nil)
                }
            }
            if let gaze = model.gaze {
                Circle().stroke(.cyan, lineWidth: 4).frame(width: 44, height: 44)
                    .position(x: gaze.x, y: gaze.y)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) {
            if case .done = model.phase {
                EmptyView()
            } else {
                Text("Esc to stop").font(.callout).foregroundStyle(.secondary).padding(.bottom, 90)
            }
        }
        .foregroundStyle(.white)
        .ignoresSafeArea()
    }

    private func results(_ report: TrackingReport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Results").font(.largeTitle.bold())
            line("Speed", report.speedPasses, "\(report.framesPerSecond.formatted(.number.precision(.fractionLength(0)))) frames per second")
            line("Gaze", report.gazePasses, "typically \(report.typicalError.formatted(.number.precision(.fractionLength(1)))) cm off")
            line("Blink", report.blinkPasses, report.blinkPasses ? "closed eyes are clear" : "closed eyes are hard to tell apart")
            Text("The blue ring shows where the app thinks you are looking.").foregroundStyle(.secondary)
            buttons(copying: report.text)
        }
        .font(.title3)
        .padding(32)
        .background(Color(white: 0.2), in: .rect(cornerRadius: 16))
    }

    private func line(_ name: String, _ passes: Bool, _ detail: String) -> some View {
        HStack {
            Text(passes ? "Pass" : "Fail").bold().foregroundStyle(passes ? .green : .orange)
                .frame(width: 50, alignment: .leading)
            Text("\(name): \(detail)")
        }
    }

    private func buttons(copying text: String?) -> some View {
        HStack {
            if let text {
                Button("Send results") {
                    NSWorkspace.shared.open(newIssue(with: text))
                    // The full-screen test would hide the browser.
                    model.endTest()
                }
                .buttonStyle(.borderedProminent)
                Button("Copy results") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }
            }
            Button("Run again") { model.startTest() }
            Button("Close") { model.endTest() }
        }
        .controlSize(.large)
    }
}

/// A GitHub page with the results filled in. Nothing is posted until the user submits it there.
private func newIssue(with text: String) -> URL {
    URL(string: "https://github.com/jomosquito/blink-cursor/issues/new")!.appending(queryItems: [
        URLQueryItem(name: "title", value: "Tracking test results"),
        URLQueryItem(name: "body", value: "```\n\(text)\n```"),
    ])
}

extension TrackingReport {
    /// Plain text for pasting into a chat or an issue.
    var text: String {
        func number(_ value: Double, _ digits: Int) -> String { String(format: "%.\(digits)f", value) }
        func verdict(_ passes: Bool) -> String { passes ? "pass" : "FAIL" }
        let perDot = checks.map { "\(number($0.error, 1))±\(number($0.jitter, 1))" }.joined(separator: ", ")
        return """
        BlinkCursor \(Updater.currentVersion) tracking test
        macOS \(ProcessInfo.processInfo.operatingSystemVersionString)
        Speed: \(verdict(speedPasses)), \(number(framesPerSecond, 1)) fps
        Gaze: \(verdict(gazePasses)), error \(number(typicalError, 1)) cm, jitter \(number(typicalJitter, 1)) cm
        Per dot (cm): \(perDot)
        Blink: \(verdict(blinkPasses)), open \(number(openMiddle, 3)) (low \(number(openLow, 3))), \
        closed \(number(closedMiddle, 3)) (high \(number(closedHigh, 3))), \
        face seen \(number(faceSeenWhileClosed * 100, 0))%
        """
    }
}
