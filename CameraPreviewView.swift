import SwiftUI
import AVFoundation

struct CameraPreviewView: UIViewRepresentable {
    let previewLayer: AVCaptureVideoPreviewLayer

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        // Ensure correct gravity
        previewLayer.videoGravity = .resizeAspectFill
        // Avoid implicit animations when sizing the layer
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.frame = view.bounds
        CATransaction.commit()

        // Add on main thread to avoid timing issues
        if Thread.isMainThread {
            view.layer.addSublayer(previewLayer)
        } else {
            DispatchQueue.main.async {
                view.layer.addSublayer(previewLayer)
            }
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        // Keep the preview layer in sync with the view’s bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.frame = uiView.bounds
        CATransaction.commit()
        // Ensure the layer is attached (in case of SwiftUI updates)
        if previewLayer.superlayer !== uiView.layer {
            uiView.layer.addSublayer(previewLayer)
            previewLayer.frame = uiView.bounds
        }
    }
}
