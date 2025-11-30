import SwiftData
import Foundation

@Model
final class PhotoAsset {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var fileURL: URL

    init(fileURL: URL) {
        self.id = UUID()
        self.createdAt = Date()
        self.fileURL = fileURL
    }
}
