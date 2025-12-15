import SwiftUI
import AVFoundation
import Combine
import CoreLocation
import ImageIO

@MainActor
final class CameraManager: NSObject, ObservableObject {

    @Published var capturedSamples: [CapturedSample] = []
    nonisolated(unsafe) private let session = AVCaptureSession()
    nonisolated(unsafe) private let photoOutput = AVCapturePhotoOutput()
    nonisolated(unsafe) private let videoOutput = AVCaptureVideoDataOutput()

    nonisolated(unsafe) private var videoDeviceInput: AVCaptureDeviceInput?
    private let sessionQueue = DispatchQueue(label: "CameraSessionQueue")
    
    private let locationManager = CLLocationManager()

    // MARK: - Live preview stream (CIImage)
    private var previewContinuation: AsyncStream<CIImage>.Continuation?

    public var previewStream: AsyncStream<CIImage> {
        AsyncStream { continuation in
            DispatchQueue.main.async { [weak self] in
                self?.previewContinuation = continuation
            }
        }
    }

    // MARK: - Configure camera session
    public func configure() async throws {
        DispatchQueue.main.async {
            self.locationManager.requestWhenInUseAuthorization()
            self.locationManager.startUpdatingLocation()
        }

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

            if self.photoOutput.isHighResolutionCaptureEnabled {
                settings.isHighResolutionPhotoEnabled = true
            }

            let desired: AVCapturePhotoOutput.QualityPrioritization = .quality
            let maxQ = self.photoOutput.maxPhotoQualityPrioritization
            settings.photoQualityPrioritization = self.clampQuality(desired, max: maxQ)

            if let location = self.locationManager.location {
                settings.metadata = [
                    kCGImagePropertyGPSDictionary as String: [
                        kCGImagePropertyGPSLatitude as String: abs(location.coordinate.latitude),
                        kCGImagePropertyGPSLatitudeRef as String: location.coordinate.latitude >= 0 ? "N" : "S",
                        kCGImagePropertyGPSLongitude as String: abs(location.coordinate.longitude),
                        kCGImagePropertyGPSLongitudeRef as String: location.coordinate.longitude >= 0 ? "E" : "W"
                    ]
                ]
            }

            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }
    
    private func clampQuality(_ desired: AVCapturePhotoOutput.QualityPrioritization,
                              max: AVCapturePhotoOutput.QualityPrioritization)
    -> AVCapturePhotoOutput.QualityPrioritization {
        if desired == .quality && max != .quality { return max }
        if desired == .balanced && max == .speed { return .speed }
        return desired
    }

    
    nonisolated private func extractCoordinate(from metadata: [String: Any]) -> CLLocationCoordinate2D? {
        guard let gps = metadata[kCGImagePropertyGPSDictionary as String] as? [String: Any],
              let lat = gps[kCGImagePropertyGPSLatitude as String] as? Double,
              let lon = gps[kCGImagePropertyGPSLongitude as String] as? Double,
              let latRef = gps[kCGImagePropertyGPSLatitudeRef as String] as? String,
              let lonRef = gps[kCGImagePropertyGPSLongitudeRef as String] as? String
        else { return nil }

        let latitude = (latRef == "S") ? -lat : lat
        let longitude = (lonRef == "W") ? -lon : lon
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

// MARK: - Photo delegate
extension CameraManager: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(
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
        let coord = extractCoordinate(from: photo.metadata)

        DispatchQueue.main.async {
            self.capturedSamples.append(
                CapturedSample(image: image, coordinate: coord)
            )
        }
    }
}

// MARK: - Live preview delegate
extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ciImage = CIImage(cvPixelBuffer: buffer)
        DispatchQueue.main.async { [weak self] in
            self?.previewContinuation?.yield(ciImage)
        }
    }
}

