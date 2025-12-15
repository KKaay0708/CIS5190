import SwiftUI
import CoreLocation
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \PhotoAsset.createdAt, order: .reverse) private var assets: [PhotoAsset]

    @StateObject private var model: ViewfinderModel
    @State private var showGallery = false
    @State private var showMap = false

    private let locationManager = CLLocationManager()

    private enum CaptureMode: String, CaseIterable, Identifiable {
        case train, val, test
        var id: String { rawValue }
        var title: String {
            switch self {
            case .train: return "Train"
            case .val: return "Val"
            case .test: return "Test"
            }
        }
        var asSplit: CaptureSplit {
            switch self {
            case .train: return .train
            case .val: return .val
            case .test: return .test
            }
        }
    }

    @State private var mode: CaptureMode = .train

    // Only used to display "Images Captured: X" for current mode
    private var countForMode: Int {
        assets.filter { $0.splitRaw == mode.rawValue }.count
    }
    
    private let latMean: Float = 0.0
    private let latStd: Float = 1.0
    private let lonMean: Float = 0.0
    private let lonStd: Float = 1.0

    init() {
        let cam = CameraManager()
        _model = StateObject(wrappedValue: ViewfinderModel(camera: cam))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Spacer()

                ViewfinderView(image: $model.viewfinderImage)
                    .frame(width: 224, height: 224)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(.secondary.opacity(0.3))
                    )

                Spacer()

                Text("Images Captured: \(countForMode)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Button {
                    model.capturePhoto()
                } label: {
                    HStack {
                        Image(systemName: "camera.fill")
                        Text("Capture").font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.blue)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                }
                .padding(.horizontal)

                HStack(spacing: 12) {
                    ForEach(CaptureMode.allCases) { m in
                        Button { mode = m } label: {
                            Text(m.title)
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .background(mode == m ? Color.accentColor : Color.gray.opacity(0.15))
                        .foregroundStyle(mode == m ? Color.white : Color.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(.horizontal)
            }
            .padding()
            .navigationTitle("Collect")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Gallery") { showGallery = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Map View") { showMap = true }
                }
            }
            .navigationDestination(isPresented: $showGallery) {
                GalleryView()
            }
            .navigationDestination(isPresented: $showMap) {
                CapturePlotMapView(
                    train: coords(for: .train),
                    val: coords(for: .val),
                    test: coords(for: .test)
                )
            }
            .task {
                await model.start()
                locationManager.requestWhenInUseAuthorization()
            }
            .onChange(of: model.capturedSamples.count) { _, _ in
                guard let last = model.capturedSamples.last else { return }
                persist(sample: last, mode: mode)
            }
        }
    }

    // MARK: - Persistence + derived map coords

    private func coords(for split: CaptureSplit) -> [CLLocationCoordinate2D] {
        assets
            .filter { $0.splitRaw == split.rawValue }
            .compactMap { asset in
                guard let lat = asset.latitude, let lon = asset.longitude else { return nil }
                return CLLocationCoordinate2D(latitude: lat, longitude: lon)
            }
    }

    private func persist(sample: CapturedSample, mode: CaptureMode) {
        print("Saved \(mode.rawValue):", sample.coordinate as Any)

        let preprocessed: UIImage?
        switch mode {
        case .train:
            preprocessed = preprocessUIImageForTrain(sample.image)
        case .val, .test:
            preprocessed = preprocessUIImageForValTest(sample.image)
        }

        guard let preprocessed else { return }

        do {
            let preURL = try saveImageToDisk(preprocessed, prefix: "\(mode.rawValue)_pre")
            let origURL = try saveImageToDisk(sample.image, prefix: "\(mode.rawValue)_orig")

            let lat = sample.coordinate?.latitude
            let lon = sample.coordinate?.longitude

            let asset = PhotoAsset(
                split: mode.asSplit,
                preprocessedFileURL: preURL,
                originalFileURL: origURL,
                latitude: lat,
                longitude: lon
            )
            modelContext.insert(asset)
            try modelContext.save()
        } catch {
            print("Persist failed: \(error)")
        }
    }

    private func saveImageToDisk(_ image: UIImage, prefix: String) throws -> URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("captures", isDirectory: true)

        if !FileManager.default.fileExists(atPath: dir.path) {
            try FileManager.default.createDirectory(
                at: dir,
                withIntermediateDirectories: true
            )
        }

        let url = dir.appendingPathComponent("\(prefix)_\(UUID().uuidString).jpg")

        guard let data = image.jpegData(compressionQuality: 0.92) else {
            throw NSError(
                domain: "SaveImage",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "JPEG encode failed"]
            )
        }

        try data.write(to: url, options: [.atomic])
        return url
    }


    // MARK: - Your preprocessing wrappers (use your existing ops)

    private func preprocessUIImageForTrain(_ image: UIImage) -> UIImage? {
        guard let resized = resize(image: image, targetSize: CGSize(width: 224, height: 224)),
              let cropped = centerCrop(image: resized, size: 224) else { return nil }
        let jittered = colorJitter(image: cropped, brightness: 0.2, contrast: 0.2, saturation: 0.2)
        let flipped = Bool.random() ? horizontalFlip(image: jittered) : jittered
        return randomRotate(image: flipped, degrees: 15)
    }

    private func preprocessUIImageForValTest(_ image: UIImage) -> UIImage? {
        resize(image: image, targetSize: CGSize(width: 224, height: 224))
    }

    // MARK: - IMAGE OPS

    private func resize(image: UIImage, targetSize: CGSize) -> UIImage? {
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    private func centerCrop(image: UIImage, size: CGFloat) -> UIImage? {
        let w = image.size.width
        let h = image.size.height
        let x = (w - size) / 2
        let y = (h - size) / 2
        let rect = CGRect(x: x, y: y, width: size, height: size)
        guard let cg = image.cgImage?.cropping(to: rect) else { return nil }
        return UIImage(cgImage: cg)
    }

    private func horizontalFlip(image: UIImage) -> UIImage {
        return UIImage(cgImage: image.cgImage!, scale: image.scale, orientation: .upMirrored)
    }

    private func randomRotate(image: UIImage, degrees: CGFloat) -> UIImage {
        let angle = CGFloat.random(in: -degrees...degrees) * (.pi / 180)
        let renderer = UIGraphicsImageRenderer(size: image.size)
        return renderer.image { ctx in
            ctx.cgContext.translateBy(x: image.size.width / 2, y: image.size.height / 2)
            ctx.cgContext.rotate(by: angle)
            ctx.cgContext.translateBy(x: -image.size.width / 2, y: -image.size.height / 2)
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    private func colorJitter(image: UIImage,
                             brightness: CGFloat,
                             contrast: CGFloat,
                             saturation: CGFloat) -> UIImage {

        let b = 1 + CGFloat.random(in: -brightness...brightness)
        let c = 1 + CGFloat.random(in: -contrast...contrast)
        let s = 1 + CGFloat.random(in: -saturation...saturation)

        let ci = CIImage(image: image)!
        let out = ci.applyingFilter("CIColorControls", parameters: [
            kCIInputBrightnessKey: b - 1,
            kCIInputContrastKey: c,
            kCIInputSaturationKey: s
        ])

        let ctx = CIContext()
        let cg = ctx.createCGImage(out, from: out.extent)!
        return UIImage(cgImage: cg)
    }

    // MARK: - NORMALIZATION (Torch-like)

    private func normalizedRGBPixelBuffer(from image: UIImage) -> CVPixelBuffer? {
        guard let cgImage = image.cgImage else { return nil }
        let width = cgImage.width
        let height = cgImage.height

        var pixelBuffer: CVPixelBuffer?
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true
        ]

        CVPixelBufferCreate(kCFAllocatorDefault,
                            width,
                            height,
                            kCVPixelFormatType_32BGRA,
                            attrs as CFDictionary,
                            &pixelBuffer)

        guard let pb = pixelBuffer else { return nil }

        CVPixelBufferLockBaseAddress(pb, [])
        defer { CVPixelBufferUnlockBaseAddress(pb, []) }

        guard let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(pb),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue |
                        CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }

        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        // IMPORTANT: This keeps BGRA UInt8 (not Float32 planar)
        // If you want true PyTorch-like Float32 CHW, tell me!

        return pb
    }

    // MARK: - Output normalization

    private func normalizeOutput(lat: Float, lon: Float) -> (Float, Float) {
        let nLat = (lat - latMean) / latStd
        let nLon = (lon - lonMean) / lonStd
        return (nLat, nLon)
    }
}

#Preview {
    ContentView()
}

