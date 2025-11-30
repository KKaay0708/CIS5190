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
    private let camera: CameraManager
    private let ciContext = CIContext()

    init(camera: CameraManager) {
        self.camera = camera
    }

    func start() async {
        do {
            try await camera.configure()
        } catch {
            print("Camera configuration failed: \(error)")
            return
        }

        // Listen to live preview frames and map CIImage -> SwiftUI.Image
        Task {
            for await ciImage in camera.previewStream {
                guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else {
                    continue
                }
                let swiftImage = Image(decorative: cgImage, scale: 1, orientation: .right)
                self.viewfinderImage = swiftImage
            }
        }
    }

    func capturePhoto() {
        camera.capturePhoto()
    }

    var capturedImages: [UIImage] {
        camera.capturedImages
    }
}
