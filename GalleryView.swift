import SwiftUI
import SwiftData

struct GalleryView: View {
    @Query(sort: \PhotoAsset.createdAt, order: .reverse)
    private var assets: [PhotoAsset]

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(assets) { asset in
                    if let img = UIImage(contentsOfFile: asset.preprocessedFileURL.path) {
                        ZStack(alignment: .topLeading) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 160)
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                            // Split badge
                            Text(labelForSplit(asset.split))
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(badgeColor(for: asset.split))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                                .padding(8)
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Gallery")
    }

    private func labelForSplit(_ split: CaptureSplit) -> String {
        switch split {
        case .train: return "Train"
        case .val: return "Val"
        case .test: return "Test"
        }
    }

    private func badgeColor(for split: CaptureSplit) -> Color {
        switch split {
        case .train: return .blue
        case .val: return .orange
        case .test: return .purple
        }
    }
}
