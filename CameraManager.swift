import SwiftUI
import AVFoundation
import Combine

final class CameraManager: NSObject, ObservableObject {

    // Photos captured in this session
    @Published var capturedImages: [UIImage] = []

    private let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()

    private var videoDeviceInput: AVCaptureDeviceInput?
    private let sessionQueue = DispatchQueue(label: "CameraSessionQueue")

    // MARK: - Live preview stream (CIImage)
    private var previewContinuation: AsyncStream<CIImage>.Continuation?

    public var previewStream: AsyncStream<CIImage> {
        AsyncStream { continuation in
            previewContinuation = continuation
        }
    }

    // MARK: - Configure camera session
    public func configure() async throws {
        try await requestCameraAccess()

        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async {
                do {
                    self.session.beginConfiguration()
                    self.session.sessionPreset = .photo

                    // Remove existing input if any
                    if let existing = self.videoDeviceInput {
                        self.session.removeInput(existing)
                        self.videoDeviceInput = nil
                    }

                    // Back wide-angle camera
                    guard let backCamera = AVCaptureDevice.default(
                        .builtInWideAngleCamera,
                        for: .video,
                        position: .back
                    ) else {
                        throw NSError(
                            domain: "CameraManager",
                            code: -1,
                            userInfo: [NSLocalizedDescriptionKey: "Back camera not available"]
                        )
                    }

                    let videoInput = try AVCaptureDeviceInput(device: backCamera)
                    guard self.session.canAddInput(videoInput) else {
                        throw NSError(
                            domain: "CameraManager",
                            code: -1,
                            userInfo: [NSLocalizedDescriptionKey: "Cannot add video input"]
                        )
                    }
                    self.session.addInput(videoInput)
                    self.videoDeviceInput = videoInput

                    // Photo output
                    if self.session.canAddOutput(self.photoOutput) {
                        self.session.addOutput(self.photoOutput)
                        self.photoOutput.isHighResolutionCaptureEnabled = true
                    } else {
                        throw NSError(
                            domain: "CameraManager",
                            code: -1,
                            userInfo: [NSLocalizedDescriptionKey: "Cannot add photo output"]
                        )
                    }

                    // Live video output for preview
                    if self.session.canAddOutput(self.videoOutput) {
                        self.videoOutput.alwaysDiscardsLateVideoFrames = true
                        self.videoOutput.setSampleBufferDelegate(
                            self,
                            queue: self.sessionQueue
                        )
                        self.session.addOutput(self.videoOutput)
                    } else {
                        throw NSError(
                            domain: "CameraManager",
                            code: -1,
                            userInfo: [NSLocalizedDescriptionKey: "Cannot add video output"]
                        )
                    }

                    self.session.commitConfiguration()
                    self.session.startRunning()
                    continuation.resume()

                } catch {
                    self.session.commitConfiguration()
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    // MARK: - Permissions
    private func requestCameraAccess() async throws {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            if !granted {
                throw NSError(
                    domain: "CameraManager",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Camera access denied"]
                )
            }
        case .denied, .restricted:
            throw NSError(
                domain: "CameraManager",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Camera access denied or restricted"]
            )
        @unknown default:
            throw NSError(
                domain: "CameraManager",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Unknown camera authorization status"]
            )
        }
    }

    // MARK: - Take photo
    public func capturePhoto() {
        sessionQueue.async {
            let settings = AVCapturePhotoSettings()
            settings.isHighResolutionPhotoEnabled = true
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }
}

// MARK: - Photo delegate
extension CameraManager: AVCapturePhotoCaptureDelegate {
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        if let error = error {
            print("Photo capture error: \(error)")
            return
        }

        guard let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data) else {
            return
        }

        DispatchQueue.main.async {
            self.capturedImages.append(image)
        }
    }
}

// MARK: - Live preview delegate
extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ciImage = CIImage(cvPixelBuffer: buffer)
        previewContinuation?.yield(ciImage)
    }
}
