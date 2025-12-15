import SwiftData
import Foundation

enum CaptureSplit: String, Codable, CaseIterable, Identifiable {
    case train, val, test
    var id: String { rawValue }
}

@Model
final class PhotoAsset {
    @Attribute(.unique) var id: UUID
    var createdAt: Date

    var splitRaw: String

    var preprocessedFileURL: URL

    var originalFileURL: URL?

    var latitude: Double?
    var longitude: Double?

    init(
        split: CaptureSplit,
        preprocessedFileURL: URL,
        originalFileURL: URL? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil
    ) {
        self.id = UUID()
        self.createdAt = Date()
        self.splitRaw = split.rawValue
        self.preprocessedFileURL = preprocessedFileURL
        self.originalFileURL = originalFileURL
        self.latitude = latitude
        self.longitude = longitude
    }

    var split: CaptureSplit { CaptureSplit(rawValue: splitRaw) ?? .train }
}
