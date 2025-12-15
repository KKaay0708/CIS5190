//
//  ViewfinderModel.swift
//  CIS5190
//
//  Created by Kaitlyn Kwan on 11/30/25.
//

import SwiftUI
import Combine

@MainActor
final class ViewfinderModel: ObservableObject {

    @Published var viewfinderImage: Image?
    @Published var capturedSamples: [CapturedSample] = []

    private let camera: CameraManager
    private let ciContext = CIContext()

    init(camera: CameraManager) {
        self.camera = camera

        camera.$capturedSamples
            .receive(on: DispatchQueue.main)
            .assign(to: &$capturedSamples)
    }

    func start() async {
        do {
            try await camera.configure()
        } catch {
            print("Camera configuration failed: \(error)")
            return
        }

        Task {
            for await ciImage in camera.previewStream {
                guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else { continue }
                self.viewfinderImage = Image(decorative: cgImage, scale: 1, orientation: .right)
            }
        }
    }

    func capturePhoto() {
        camera.capturePhoto()
    }
}
