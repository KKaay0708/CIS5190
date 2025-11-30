import SwiftUI
import AVFoundation

struct ContentView: View {
    @StateObject private var cameraManager = CameraManager()
    @StateObject private var model: ViewfinderModel
    @State private var showGallery = false

    init() {
        let cam = CameraManager()
        _cameraManager = StateObject(wrappedValue: cam)
        _model = StateObject(wrappedValue: ViewfinderModel(camera: cam))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                ViewfinderView(image: $model.viewfinderImage)
                    .aspectRatio(3 / 4, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(.secondary.opacity(0.3))
                    )

                Spacer()

                Button {
                    model.capturePhoto()
                } label: {
                    HStack {
                        Image(systemName: "camera.fill")
                        Text("Capture")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.blue)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                }
                .padding(.horizontal)
            }
            .padding()
            .navigationTitle("Collect")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Gallery") {
                        showGallery = true
                    }
                    .disabled(model.capturedImages.isEmpty)
                }
            }
            .navigationDestination(isPresented: $showGallery) {
                GalleryView(images: model.capturedImages)
            }
            .task {
                await model.start()
            }
        }
    }
}

#Preview {
    ContentView()
}
