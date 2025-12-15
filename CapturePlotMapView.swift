import SwiftUI
import MapKit
import CoreLocation

struct CapturePlotMapView: View {

    let train: [CLLocationCoordinate2D]
    let val: [CLLocationCoordinate2D]
    let test: [CLLocationCoordinate2D]

    @State private var region = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 37.3349, longitude: -122.0090), // temporary
        span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
    )

    var body: some View {
        Map(coordinateRegion: $region, annotationItems: annotations) { item in
            MapAnnotation(coordinate: item.coordinate) {
                Circle()
                    .fill(item.color)
                    .frame(width: 10, height: 10)
                    .overlay(
                        Circle()
                            .stroke(.white, lineWidth: 1)
                    )
            }
        }
        .navigationTitle("Capture Map")
        .onAppear {
            updateRegion()
        }
        .onChange(of: annotations.count) { _, _ in
            updateRegion()
        }
    }

    // MARK: - Annotation model

    private struct AnnotationItem: Identifiable {
        let id = UUID()
        let coordinate: CLLocationCoordinate2D
        let color: Color
    }

    private var annotations: [AnnotationItem] {
        train.map { AnnotationItem(coordinate: $0, color: .blue) } +
        val.map { AnnotationItem(coordinate: $0, color: .orange) } +
        test.map { AnnotationItem(coordinate: $0, color: .green) }
    }

    // MARK: - Region fitting

    private func updateRegion() {
        let all = annotations.map { $0.coordinate }
        guard !all.isEmpty else { return }

        let lats = all.map { $0.latitude }
        let lons = all.map { $0.longitude }

        let minLat = lats.min()!
        let maxLat = lats.max()!
        let minLon = lons.min()!
        let maxLon = lons.max()!

        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2,
            longitude: (minLon + maxLon) / 2
        )

        // Add padding so dots aren't at edges
        let span = MKCoordinateSpan(
            latitudeDelta: max(0.002, (maxLat - minLat) * 1.4),
            longitudeDelta: max(0.002, (maxLon - minLon) * 1.4)
        )

        region = MKCoordinateRegion(center: center, span: span)
    }
}
