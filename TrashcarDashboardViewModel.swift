import Foundation
import MapKit
import Observation
import SwiftUI

@MainActor
@Observable
final class TrashcarDashboardViewModel {
    private(set) var vehicles: [TrashVehicle] = []
    var selectedDistrict = "全部"
    var searchText = ""
    var sortOption: VehicleSortOption = .latest
    var selectedVehicle: TrashVehicle?
    var addressQuery = ""
    var searchedAddress: String?
    var searchedCoordinate: CLLocationCoordinate2D?
    var nearbySearchRadiusMeters: CLLocationDistance = 3000
    var nearbyRouteCandidates: [NearbyRouteCandidate] = []
    var isSearchingAddress = false
    var addressSearchError: String?
    var refreshState: TrashcarRefreshState = .loading
    var dataStatusMessage = "準備更新新北市垃圾車資料"
    var lastSuccessfulRefreshAt: Date?
    var lastCheckedAt: Date?
    var nextRefreshAt: Date?
    var countdownRemainingSeconds = Int(TrashcarDataService.refreshInterval)
    var isRefreshingData = false
    var mapPosition: MapCameraPosition = .region(MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 25.08, longitude: 121.55),
        span: MKCoordinateSpan(latitudeDelta: 0.42, longitudeDelta: 0.72)
    ))

    static let allDistrictsTitle = "全部"

    private static let defaultRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 25.08, longitude: 121.55),
        span: MKCoordinateSpan(latitudeDelta: 0.42, longitudeDelta: 0.72)
    )
    private static let newTaipeiSearchCenter = CLLocationCoordinate2D(latitude: 25.08, longitude: 121.55)
    private static let newTaipeiSearchRadius: CLLocationDistance = 45_000

    @ObservationIgnored private let dataService = TrashcarDataService()
    @ObservationIgnored private var currentGeocodingRequest: MKGeocodingRequest?
    @ObservationIgnored private var refreshLoopTask: Task<Void, Never>?
    @ObservationIgnored private var countdownTask: Task<Void, Never>?
    @ObservationIgnored private var currentSnapshot: TrashcarDataSnapshot?

    init(loader: (() -> [TrashVehicle])? = nil) {
        vehicles = loader?() ?? TrashcarCSVLoader.loadVehicles()
        focusMap(on: filteredVehicles, animated: false)
    }

    var filteredVehicles: [TrashVehicle] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let filtered = vehicles.filter { vehicle in
            let districtMatches = selectedDistrict == Self.allDistrictsTitle || vehicle.cityName == selectedDistrict
            let queryMatches = query.isEmpty
                || vehicle.car.lowercased().contains(query)
                || vehicle.lineID.lowercased().contains(query)
                || vehicle.location.lowercased().contains(query)
                || vehicle.cityName.lowercased().contains(query)
            return districtMatches && queryMatches
        }

        switch sortOption {
        case .latest:
            return filtered.sorted { $0.reportedAt > $1.reportedAt }
        case .district:
            return filtered.sorted {
                if $0.cityName == $1.cityName { return $0.car < $1.car }
                return $0.cityName < $1.cityName
            }
        case .car:
            return filtered.sorted { $0.car < $1.car }
        }
    }

    var districtOptions: [String] {
        [Self.allDistrictsTitle] + vehicles.map(\.cityName).uniqueSorted()
    }

    var totalVehicleCount: Int {
        Set(vehicles.map(\.car)).count
    }

    var districtCount: Int {
        Set(vehicles.map(\.cityName)).count
    }

    var routeCount: Int {
        Set(vehicles.map(\.lineID)).count
    }

    var mappableVehicleCount: Int {
        vehicles.filter(\.isMappable).count
    }

    var latestReportText: String {
        vehicles.max(by: { $0.reportedAt < $1.reportedAt })?.rawTime ?? "無資料"
    }

    var earliestReportText: String {
        vehicles.min(by: { $0.reportedAt < $1.reportedAt })?.rawTime ?? "無資料"
    }

    var districtSummaries: [DistrictSummary] {
        Dictionary(grouping: vehicles, by: \.cityName)
            .map { DistrictSummary(cityName: $0.key, count: $0.value.count) }
            .sorted { lhs, rhs in
                if lhs.count == rhs.count { return lhs.cityName < rhs.cityName }
                return lhs.count > rhs.count
            }
    }

    var freshnessBuckets: [FreshnessBucket] {
        guard let latestReportDate = vehicles.map(\.reportedAt).max() else { return [] }

        let ranges: [(title: String, level: FreshnessLevel, contains: (TimeInterval) -> Bool)] = [
            ("5 分鐘內", .current, { $0 <= 5 * 60 }),
            ("5-15 分鐘", .watch, { $0 > 5 * 60 && $0 <= 15 * 60 }),
            ("15-30 分鐘", .stale, { $0 > 15 * 60 && $0 <= 30 * 60 }),
            ("30 分鐘以上", .old, { $0 > 30 * 60 })
        ]

        return ranges.map { range in
            let count = vehicles.filter { vehicle in
                range.contains(latestReportDate.timeIntervalSince(vehicle.reportedAt))
            }.count
            return FreshnessBucket(title: range.title, count: count, level: range.level)
        }
    }

    var reportTimeBuckets: [ReportTimeBucket] {
        guard let earliestReportDate = vehicles.map(\.reportedAt).min(),
              let latestReportDate = vehicles.map(\.reportedAt).max() else {
            return []
        }

        let interval: TimeInterval = 15 * 60
        let firstBucketStart = Date(timeIntervalSince1970: floor(earliestReportDate.timeIntervalSince1970 / interval) * interval)
        let lastBucketStart = Date(timeIntervalSince1970: floor(latestReportDate.timeIntervalSince1970 / interval) * interval)

        var buckets: [ReportTimeBucket] = []
        var bucketStart = firstBucketStart
        while bucketStart <= lastBucketStart {
            let bucketEnd = bucketStart.addingTimeInterval(interval)
            let count = vehicles.filter { vehicle in
                vehicle.reportedAt >= bucketStart && vehicle.reportedAt < bucketEnd
            }.count
            buckets.append(ReportTimeBucket(start: bucketStart, end: bucketEnd, count: count))
            bucketStart = bucketEnd
        }

        return buckets
    }

    var filteredDistrictSummaries: [DistrictSummary] {
        Dictionary(grouping: filteredVehicles, by: \.cityName)
            .map { DistrictSummary(cityName: $0.key, count: $0.value.count) }
            .sorted { lhs, rhs in
                if lhs.count == rhs.count { return lhs.cityName < rhs.cityName }
                return lhs.count > rhs.count
            }
    }

    var filteredCount: Int {
        filteredVehicles.count
    }

    var countdownProgress: Double {
        let interval = TrashcarDataService.refreshInterval
        return max(0, min(1, Double(countdownRemainingSeconds) / interval))
    }

    var countdownText: String {
        isRefreshingData ? "更新中" : "\(countdownRemainingSeconds)"
    }

    var lastSuccessfulRefreshText: String {
        lastSuccessfulRefreshAt.map { Self.statusTimeFormatter.string(from: $0) } ?? "尚未成功"
    }

    func startDataUpdates() {
        guard refreshLoopTask == nil else { return }

        countdownTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                self.updateCountdown()
                try? await Task.sleep(for: .seconds(1))
            }
        }

        refreshLoopTask = Task { [weak self] in
            guard let self else { return }
            await self.loadCacheIfAvailable()
            await self.refreshVehicles(resetCountdown: true)

            while !Task.isCancelled {
                self.nextRefreshAt = Date().addingTimeInterval(TrashcarDataService.refreshInterval)
                try? await Task.sleep(for: .seconds(TrashcarDataService.refreshInterval))
                await self.refreshVehicles(resetCountdown: true)
            }
        }
    }

    func stopDataUpdates() {
        refreshLoopTask?.cancel()
        refreshLoopTask = nil
        countdownTask?.cancel()
        countdownTask = nil
    }

    func refreshVehiclesManually() {
        Task { [weak self] in
            await self?.refreshVehicles(resetCountdown: true)
        }
    }

    private func loadCacheIfAvailable() async {
        guard let snapshot = dataService.loadCachedSnapshot() else { return }
        currentSnapshot = snapshot
        apply(snapshot, state: .cacheFallback, message: "目前顯示快取資料")
    }

    private func refreshVehicles(resetCountdown: Bool) async {
        guard !isRefreshingData else { return }

        withAnimation(.snappy) {
            isRefreshingData = true
            refreshState = .loading
            dataStatusMessage = "正在更新新北市垃圾車資料"
        }

        let result = await dataService.refresh(using: currentSnapshot)
        lastCheckedAt = result.checkedAt

        if let snapshot = result.snapshot {
            currentSnapshot = snapshot
            apply(snapshot, state: result.state, message: result.message)
        } else {
            withAnimation(.snappy) {
                refreshState = result.state
                dataStatusMessage = result.message
            }
        }

        withAnimation(.snappy) {
            isRefreshingData = false
            if resetCountdown {
                nextRefreshAt = Date().addingTimeInterval(TrashcarDataService.refreshInterval)
                countdownRemainingSeconds = Int(TrashcarDataService.refreshInterval)
            }
        }
    }

    private func apply(_ snapshot: TrashcarDataSnapshot, state: TrashcarRefreshState, message: String) {
        withAnimation(.snappy) {
            vehicles = snapshot.vehicles
            refreshState = state
            dataStatusMessage = message
            lastSuccessfulRefreshAt = snapshot.fetchedAt
            if let searchedCoordinate {
                nearbyRouteCandidates = makeNearbyCandidates(from: searchedCoordinate, radiusMeters: nearbySearchRadiusMeters)
                selectedVehicle = nearbyRouteCandidates.first?.vehicle ?? selectedVehicle
            }
        }
        resetMap()
    }

    private func updateCountdown() {
        guard let nextRefreshAt else {
            countdownRemainingSeconds = Int(TrashcarDataService.refreshInterval)
            return
        }
        countdownRemainingSeconds = max(0, Int(ceil(nextRefreshAt.timeIntervalSinceNow)))
    }

    func selectDistrict(_ district: String) {
        withAnimation(.snappy) {
            selectedDistrict = district
            selectedVehicle = nil
        }
        focusMap(on: filteredVehicles, animated: true)
    }

    func updateSearch(_ text: String) {
        withAnimation(.snappy) {
            searchText = text
            selectedVehicle = nil
        }
        focusMap(on: filteredVehicles, animated: true)
    }

    func selectVehicle(_ vehicle: TrashVehicle) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
            selectedVehicle = vehicle
            mapPosition = .region(
                MKCoordinateRegion(
                    center: vehicle.coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.015, longitudeDelta: 0.015)
                )
            )
        }
    }

    func resetFilters() {
        withAnimation(.snappy) {
            selectedDistrict = Self.allDistrictsTitle
            searchText = ""
            sortOption = .latest
            selectedVehicle = nil
        }
        focusMap(on: vehicles, animated: true)
    }

    func resetMap() {
        if let searchedCoordinate, !nearbyRouteCandidates.isEmpty {
            focusMap(on: searchedCoordinate, candidates: nearbyRouteCandidates, animated: true)
        } else {
            focusMap(on: filteredVehicles, animated: true)
        }
    }

    func searchNearbyRoutes() async {
        let query = addressQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            withAnimation(.snappy) {
                addressSearchError = "請先輸入地址或路名"
                nearbyRouteCandidates = []
                searchedAddress = nil
                searchedCoordinate = nil
            }
            return
        }

        currentGeocodingRequest?.cancel()
        withAnimation(.snappy) {
            isSearchingAddress = true
            addressSearchError = nil
        }

        do {
            let coordinate = try await geocodeAddress(query)
            let candidates = makeNearbyCandidates(from: coordinate, radiusMeters: nearbySearchRadiusMeters)
            withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                searchedAddress = query
                searchedCoordinate = coordinate
                nearbyRouteCandidates = candidates
                selectedVehicle = candidates.first?.vehicle
                addressSearchError = candidates.isEmpty ? "\(Int(nearbySearchRadiusMeters / 1000)) 公里內沒有找到可參考車輛，可擴大範圍再查詢。" : nil
                isSearchingAddress = false
            }
            focusMap(on: coordinate, candidates: candidates, animated: true)
        } catch {
            withAnimation(.snappy) {
                isSearchingAddress = false
                nearbyRouteCandidates = []
                searchedAddress = nil
                searchedCoordinate = nil
                addressSearchError = "找不到此地址，請補上新北市行政區或路名。"
            }
        }
    }

    func expandNearbySearch() {
        nearbySearchRadiusMeters = min(nearbySearchRadiusMeters + 2000, 10_000)
        guard let searchedCoordinate else { return }
        let candidates = makeNearbyCandidates(from: searchedCoordinate, radiusMeters: nearbySearchRadiusMeters)
        withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
            nearbyRouteCandidates = candidates
            selectedVehicle = candidates.first?.vehicle
            addressSearchError = candidates.isEmpty ? "\(Int(nearbySearchRadiusMeters / 1000)) 公里內沒有找到可參考車輛，建議改用行政區或路名查詢。" : nil
        }
        focusMap(on: searchedCoordinate, candidates: candidates, animated: true)
    }

    func clearAddressSearch() {
        currentGeocodingRequest?.cancel()
        withAnimation(.snappy) {
            addressQuery = ""
            searchedAddress = nil
            searchedCoordinate = nil
            nearbyRouteCandidates = []
            addressSearchError = nil
            isSearchingAddress = false
            nearbySearchRadiusMeters = 3000
        }
        resetMap()
    }

    func selectNearbyCandidate(_ candidate: NearbyRouteCandidate) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
            selectedVehicle = candidate.vehicle
        }
        if let searchedCoordinate {
            focusMap(on: searchedCoordinate, candidates: [candidate], animated: true)
        } else {
            selectVehicle(candidate.vehicle)
        }
    }

    private func focusMap(on vehicles: [TrashVehicle], animated: Bool) {
        let mappableVehicles = vehicles.filter(\.isMappable)
        guard !mappableVehicles.isEmpty else {
            mapPosition = .region(Self.defaultRegion)
            return
        }

        let coordinates = mappableVehicles.map(\.coordinate)
        setMapRegion(for: coordinates, minimumDelta: 0.02, paddingMultiplier: 1.35, animated: animated)
    }

    private func focusMap(on userCoordinate: CLLocationCoordinate2D, candidates: [NearbyRouteCandidate], animated: Bool) {
        let coordinates = [userCoordinate] + candidates.map { $0.vehicle.coordinate }
        setMapRegion(for: coordinates, minimumDelta: 0.012, paddingMultiplier: 1.8, animated: animated)
    }

    private func setMapRegion(
        for coordinates: [CLLocationCoordinate2D],
        minimumDelta: CLLocationDegrees,
        paddingMultiplier: Double,
        animated: Bool
    ) {
        guard !coordinates.isEmpty else { return }

        let latitudes = coordinates.map(\.latitude)
        let longitudes = coordinates.map(\.longitude)
        guard let minLatitude = latitudes.min(),
              let maxLatitude = latitudes.max(),
              let minLongitude = longitudes.min(),
              let maxLongitude = longitudes.max() else {
            return
        }

        let center = CLLocationCoordinate2D(
            latitude: (minLatitude + maxLatitude) / 2,
            longitude: (minLongitude + maxLongitude) / 2
        )
        let span = MKCoordinateSpan(
            latitudeDelta: max((maxLatitude - minLatitude) * paddingMultiplier, minimumDelta),
            longitudeDelta: max((maxLongitude - minLongitude) * paddingMultiplier, minimumDelta)
        )
        let region = MKCoordinateRegion(center: center, span: span)

        if animated {
            withAnimation(.easeInOut(duration: 0.45)) {
                mapPosition = .region(region)
            }
        } else {
            mapPosition = .region(region)
        }
    }

    private func geocodeAddress(_ address: String) async throws -> CLLocationCoordinate2D {
        let searchText = address.contains("新北") ? address : "新北市 \(address)"
        guard let request = MKGeocodingRequest(addressString: searchText) else {
            throw MKError(.placemarkNotFound)
        }

        request.region = MKCoordinateRegion(
            center: Self.newTaipeiSearchCenter,
            latitudinalMeters: Self.newTaipeiSearchRadius * 2,
            longitudinalMeters: Self.newTaipeiSearchRadius * 2
        )
        request.preferredLocale = Locale(identifier: "zh_TW")
        currentGeocodingRequest = request
        defer {
            if currentGeocodingRequest === request {
                currentGeocodingRequest = nil
            }
        }

        guard let coordinate = try await request.mapItems.first?.location.coordinate else {
            throw MKError(.placemarkNotFound)
        }
        return coordinate
    }

    private func makeNearbyCandidates(
        from coordinate: CLLocationCoordinate2D,
        radiusMeters: CLLocationDistance
    ) -> [NearbyRouteCandidate] {
        guard let latestReportDate = vehicles.map(\.reportedAt).max() else { return [] }

        let userLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let rankedVehicles = vehicles
            .filter(\.isMappable)
            .map { vehicle -> NearbyRouteCandidate in
                let vehicleLocation = CLLocation(latitude: vehicle.latitude, longitude: vehicle.longitude)
                return NearbyRouteCandidate(
                    rank: 0,
                    vehicle: vehicle,
                    distanceMeters: userLocation.distance(from: vehicleLocation),
                    freshnessInterval: latestReportDate.timeIntervalSince(vehicle.reportedAt)
                )
            }
            .filter { $0.distanceMeters <= radiusMeters }
            .sorted { lhs, rhs in
                let lhsFreshness = freshnessRank(for: lhs.freshnessInterval)
                let rhsFreshness = freshnessRank(for: rhs.freshnessInterval)
                if lhsFreshness == rhsFreshness {
                    return lhs.distanceMeters < rhs.distanceMeters
                }
                return lhsFreshness < rhsFreshness
            }

        var seenRouteIDs: Set<String> = []
        var candidates: [NearbyRouteCandidate] = []
        for candidate in rankedVehicles where !seenRouteIDs.contains(candidate.vehicle.lineID) {
            seenRouteIDs.insert(candidate.vehicle.lineID)
            candidates.append(
                NearbyRouteCandidate(
                    rank: candidates.count + 1,
                    vehicle: candidate.vehicle,
                    distanceMeters: candidate.distanceMeters,
                    freshnessInterval: candidate.freshnessInterval
                )
            )
            if candidates.count == 5 { break }
        }
        return candidates
    }

    private static let statusTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_TW")
        formatter.timeZone = TimeZone(identifier: "Asia/Taipei")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private func freshnessRank(for interval: TimeInterval) -> Int {
        switch interval {
        case let value where value <= 5 * 60:
            return 0
        case let value where value <= 15 * 60:
            return 1
        case let value where value <= 30 * 60:
            return 2
        default:
            return 3
        }
    }
}

private extension Array where Element == String {
    func uniqueSorted() -> [String] {
        Array(Set(self)).sorted()
    }
}
