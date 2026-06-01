import Foundation
import MapKit

struct TrashVehicle: Identifiable, Hashable, Codable {
    let id: String
    let lineID: String
    let car: String
    let reportedAt: Date
    let rawTime: String
    let location: String
    let longitude: Double
    let latitude: Double
    let cityID: String
    let cityName: String

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var isMappable: Bool {
        longitude.isFinite && latitude.isFinite
    }
}

struct DistrictSummary: Identifiable, Hashable {
    let cityName: String
    let count: Int

    var id: String { cityName }
}

enum FreshnessLevel: String, Hashable {
    case current
    case watch
    case stale
    case old
}

struct FreshnessBucket: Identifiable, Hashable {
    let title: String
    let count: Int
    let level: FreshnessLevel

    var id: String { title }
}

struct ReportTimeBucket: Identifiable, Hashable {
    let start: Date
    let end: Date
    let count: Int

    var id: Date { start }
}

enum VehicleSortOption: String, CaseIterable, Identifiable {
    case latest = "最新回報"
    case district = "行政區"
    case car = "車牌"

    var id: String { rawValue }
}
