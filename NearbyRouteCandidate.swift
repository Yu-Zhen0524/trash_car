import CoreLocation
import Foundation

struct NearbyRouteCandidate: Identifiable, Hashable {
    let rank: Int
    let vehicle: TrashVehicle
    let distanceMeters: CLLocationDistance
    let freshnessInterval: TimeInterval

    var id: String { vehicle.id }

    var distanceText: String {
        if distanceMeters >= 1000 {
            return String(format: "距離約 %.1f 公里", distanceMeters / 1000)
        }
        return "距離約 \(Int(distanceMeters.rounded())) 公尺"
    }

    var freshnessText: String {
        let minutes = max(Int(freshnessInterval / 60), 0)
        if minutes < 1 {
            return "最後回報：資料最新時間"
        }
        if minutes < 60 {
            return "最後回報：比最新資料早 \(minutes) 分鐘"
        }
        return "最後回報：比最新資料早 \(minutes / 60) 小時"
    }

    var confidenceText: String {
        switch freshnessInterval {
        case let value where value <= 5 * 60:
            return "可信度高：5 分鐘內回報"
        case let value where value <= 15 * 60:
            return "可信度中：15 分鐘內回報"
        default:
            return "可信度低：超過 15 分鐘未更新"
        }
    }

    var badgeText: String {
        switch rank {
        case 1:
            return "推薦"
        case 2:
            return "較近"
        default:
            return "候選"
        }
    }
}
