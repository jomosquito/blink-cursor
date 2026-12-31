import AVFoundation
import GazeCore
import SwiftUI

/// Mirrored live camera picture with the detected eye outlines and pupils drawn on top.
struct CameraView: View {
    let session: AVCaptureSession
    let frame: TrackedFrame?

    var body: some View {
        CameraPicture(session: session)
            .overlay {
                Canvas { context, size in
                    guard let frame, let face = frame.face else { return }
                    func place(_ point: Vec2) -> CGPoint {
                        CGPoint(
                            x: (1 - point.x / frame.imageSize.width) * size.width,
                            y: (1 - point.y / frame.imageSize.height) * size.height
                        )
                    }
                    for eye in [face.leftEye, face.rightEye] {
                        var outline = Path()
                        outline.addLines(eye.outline.map(place))
                        outline.closeSubpath()
                        context.stroke(outline, with: .color(.yellow), lineWidth: 1)
                        let pupil = place(eye.pupil)
                        context.fill(
                            Path(ellipseIn: CGRect(x: pupil.x - 2.5, y: pupil.y - 2.5, width: 5, height: 5)),
                            with: .color(.red)
                        )
                    }
                }
            }
            .aspectRatio(frame?.imageSize ?? CGSize(width: 16, height: 9), contentMode: .fit)
    }
}

private struct CameraPicture: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resize
        if let connection = layer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        let view = NSView()
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
