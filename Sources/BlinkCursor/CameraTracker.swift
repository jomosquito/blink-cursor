import AVFoundation
import GazeCore
import Vision

/// The result of looking for a face in one camera frame.
struct TrackedFrame {
    /// Capture time in seconds.
    var time: Double
    var imageSize: CGSize
    var face: FaceSample?
}

/// Reads the camera and finds the face in each frame. Frames are analyzed and dropped, never stored.
final class CameraTracker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    struct NoCamera: LocalizedError {
        var errorDescription: String? { "No camera found." }
    }

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "camera", qos: .userInteractive)
    private let onFrame: @MainActor (TrackedFrame) -> Void

    init(onFrame: @escaping @MainActor (TrackedFrame) -> Void) {
        self.onFrame = onFrame
    }

    func start() throws {
        // Prefer the built-in camera: the default can be a nearby iPhone.
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified)
            ?? AVCaptureDevice.default(for: .video) else { throw NoCamera() }
        let input = try AVCaptureDeviceInput(device: camera)
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ]
        output.setSampleBufferDelegate(self, queue: queue)

        session.beginConfiguration()
        guard session.canAddInput(input), session.canAddOutput(output) else {
            session.commitConfiguration()
            throw NoCamera()
        }
        session.addInput(input)
        session.addOutput(output)
        // The pupil covers only a few pixels, so use full resolution when the camera has it.
        session.sessionPreset = session.canSetSessionPreset(.hd1920x1080) ? .hd1920x1080 : .high
        session.commitConfiguration()
        queue.async { [session] in session.startRunning() }
    }

    func captureOutput(
        _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection
    ) {
        guard let image = sampleBuffer.imageBuffer else { return }
        let size = CGSize(width: CVPixelBufferGetWidth(image), height: CVPixelBufferGetHeight(image))
        let time = sampleBuffer.presentationTimeStamp.seconds
        let request = VNDetectFaceLandmarksRequest()
        // A failed request is treated like a frame without a face.
        try? VNImageRequestHandler(cvPixelBuffer: image, orientation: .up).perform([request])
        let largest = request.results?.max { $0.boundingBox.width < $1.boundingBox.width }
        let frame = TrackedFrame(
            time: time, imageSize: size, face: largest.flatMap { sample(from: $0, size: size, time: time) }
        )
        let onFrame = onFrame
        DispatchQueue.main.async { onFrame(frame) }
    }

    private func sample(from observation: VNFaceObservation, size: CGSize, time: Double) -> FaceSample? {
        guard let landmarks = observation.landmarks,
              let leftEye = landmarks.leftEye, let rightEye = landmarks.rightEye,
              let leftPupil = landmarks.leftPupil, let rightPupil = landmarks.rightPupil,
              let nose = landmarks.nose else { return nil }

        func points(_ region: VNFaceLandmarkRegion2D) -> [Vec2] {
            region.pointsInImage(imageSize: size).map { Vec2($0.x, $0.y) }
        }
        func middle(_ region: VNFaceLandmarkRegion2D) -> Vec2? {
            let all = points(region)
            return all.isEmpty ? nil : all.reduce(Vec2.zero, +) / Double(all.count)
        }
        guard let left = middle(leftPupil), let right = middle(rightPupil), let noseMiddle = middle(nose) else {
            return nil
        }
        return FaceSample(
            time: time,
            leftEye: EyeShape(outline: points(leftEye), pupil: left),
            rightEye: EyeShape(outline: points(rightEye), pupil: right),
            nose: noseMiddle / size.width,
            faceWidth: observation.boundingBox.width,
            yaw: observation.yaw?.doubleValue ?? 0,
            pitch: observation.pitch?.doubleValue ?? 0
        )
    }
}
