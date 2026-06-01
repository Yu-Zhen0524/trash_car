import Foundation

struct TrashcarDataSnapshot: Codable, Hashable {
    let vehicles: [TrashVehicle]
    let fetchedAt: Date
    let latestReportAt: Date?
    let sourceURL: String
    let httpStatusCode: Int
    let eTag: String?
    let lastModified: String?
    let rawResponse: String
}

enum TrashcarRefreshState: Hashable {
    case loading
    case live
    case unchanged
    case cacheFallback
    case offline
    case invalidData

    var title: String {
        switch self {
        case .loading:
            return "更新中"
        case .live:
            return "已連線"
        case .unchanged:
            return "已檢查"
        case .cacheFallback:
            return "使用快取"
        case .offline:
            return "連線失敗"
        case .invalidData:
            return "格式異常"
        }
    }

    var systemImage: String {
        switch self {
        case .loading:
            return "arrow.triangle.2.circlepath"
        case .live:
            return "wifi"
        case .unchanged:
            return "checkmark.circle"
        case .cacheFallback:
            return "externaldrive"
        case .offline:
            return "wifi.slash"
        case .invalidData:
            return "exclamationmark.triangle"
        }
    }
}

struct TrashcarRefreshResult: Hashable {
    let state: TrashcarRefreshState
    let snapshot: TrashcarDataSnapshot?
    let checkedAt: Date
    let message: String
}

enum TrashcarDataServiceError: Error {
    case invalidMetadata
    case datasetNotFound
    case invalidResponse
    case invalidData
}

@MainActor
final class TrashcarDataService {
    static let refreshInterval: TimeInterval = 60

    private let metadataURL = URL(string: "https://data.ntpc.gov.tw/api/v1/openapi/units/1220000")!
    private let targetSummary = "新北市垃圾清運車輛所在位置"
    private let session: URLSession
    private let cacheURL: URL

    init(session: URLSession = .shared) {
        self.session = session
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directoryURL = baseURL.appendingPathComponent("Trashcar", isDirectory: true)
        try? FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        cacheURL = directoryURL.appendingPathComponent("vehicle-cache.json")
    }

    func loadCachedSnapshot() -> TrashcarDataSnapshot? {
        guard let data = try? Data(contentsOf: cacheURL) else { return nil }
        return try? JSONDecoder.trashcar.decode(TrashcarDataSnapshot.self, from: data)
    }

    func refresh(using cachedSnapshot: TrashcarDataSnapshot?) async -> TrashcarRefreshResult {
        let checkedAt = Date()

        do {
            let datasetURL = try await discoverDatasetURL()
            let result = try await fetchDataset(from: datasetURL, cachedSnapshot: cachedSnapshot)
            return result
        } catch TrashcarDataServiceError.invalidData {
            if let cachedSnapshot {
                return TrashcarRefreshResult(
                    state: .invalidData,
                    snapshot: cachedSnapshot,
                    checkedAt: checkedAt,
                    message: "資料來源格式異常，已保留上次可用資料"
                )
            }
            return TrashcarRefreshResult(
                state: .invalidData,
                snapshot: nil,
                checkedAt: checkedAt,
                message: "資料來源格式異常，無可用快取"
            )
        } catch {
            if let cachedSnapshot {
                return TrashcarRefreshResult(
                    state: .cacheFallback,
                    snapshot: cachedSnapshot,
                    checkedAt: checkedAt,
                    message: "連線失敗，目前顯示快取資料"
                )
            }
            return TrashcarRefreshResult(
                state: .offline,
                snapshot: nil,
                checkedAt: checkedAt,
                message: "無法取得資料，請檢查網路後重試"
            )
        }
    }

    private func discoverDatasetURL() async throws -> URL {
        let (data, response) = try await session.data(from: metadataURL)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw TrashcarDataServiceError.invalidResponse
        }

        let object = try JSONSerialization.jsonObject(with: data)
        guard let root = object as? [String: Any],
              let paths = root["paths"] as? [String: Any] else {
            throw TrashcarDataServiceError.invalidMetadata
        }

        let matches = paths.compactMap { path, value -> String? in
            guard let methods = value as? [String: Any] else { return nil }
            let hasTargetSummary = methods.values.contains { method in
                guard let operation = method as? [String: Any],
                      let summary = operation["summary"] as? String else {
                    return false
                }
                return summary == targetSummary
            }
            return hasTargetSummary ? path : nil
        }

        guard let selectedPath = matches.first(where: { $0.hasSuffix("/json") }) ?? matches.first else {
            throw TrashcarDataServiceError.datasetNotFound
        }

        guard var components = URLComponents(url: metadataURL, resolvingAgainstBaseURL: false) else {
            throw TrashcarDataServiceError.invalidMetadata
        }
        components.path = selectedPath
        components.queryItems = [
            URLQueryItem(name: "page", value: "0"),
            URLQueryItem(name: "size", value: "1000")
        ]

        guard let url = components.url else {
            throw TrashcarDataServiceError.invalidMetadata
        }
        return url
    }

    private func fetchDataset(
        from url: URL,
        cachedSnapshot: TrashcarDataSnapshot?
    ) async throws -> TrashcarRefreshResult {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let eTag = cachedSnapshot?.eTag {
            request.setValue(eTag, forHTTPHeaderField: "If-None-Match")
        }
        if let lastModified = cachedSnapshot?.lastModified {
            request.setValue(lastModified, forHTTPHeaderField: "If-Modified-Since")
        }

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw TrashcarDataServiceError.invalidResponse
        }

        if httpResponse.statusCode == 304, let cachedSnapshot {
            return TrashcarRefreshResult(
                state: .unchanged,
                snapshot: cachedSnapshot,
                checkedAt: Date(),
                message: "已檢查，資料未變更"
            )
        }

        guard (200..<300).contains(httpResponse.statusCode) else {
            throw TrashcarDataServiceError.invalidResponse
        }

        let vehicles = try parseVehicles(from: data, sourceURL: url)
        guard !vehicles.isEmpty else {
            throw TrashcarDataServiceError.invalidData
        }

        let snapshot = TrashcarDataSnapshot(
            vehicles: vehicles,
            fetchedAt: Date(),
            latestReportAt: vehicles.map(\.reportedAt).max(),
            sourceURL: url.absoluteString,
            httpStatusCode: httpResponse.statusCode,
            eTag: httpResponse.value(forHTTPHeaderField: "ETag"),
            lastModified: httpResponse.value(forHTTPHeaderField: "Last-Modified"),
            rawResponse: String(data: data, encoding: .utf8) ?? ""
        )
        save(snapshot)

        return TrashcarRefreshResult(
            state: .live,
            snapshot: snapshot,
            checkedAt: Date(),
            message: "已連線，資料更新於 \(Self.timeFormatter.string(from: snapshot.fetchedAt))"
        )
    }

    private func save(_ snapshot: TrashcarDataSnapshot) {
        guard let data = try? JSONEncoder.trashcar.encode(snapshot) else { return }
        try? data.write(to: cacheURL, options: [.atomic])
    }

    private func parseVehicles(from data: Data, sourceURL: URL) throws -> [TrashVehicle] {
        if sourceURL.path.hasSuffix("/csv"), let content = String(data: data, encoding: .utf8) {
            return TrashcarCSVLoader.parse(content)
        }

        let object = try JSONSerialization.jsonObject(with: data)
        let records = extractRecords(from: object)
        let vehicles = records.enumerated().compactMap { index, record in
            makeVehicle(from: record, index: index)
        }

        if !vehicles.isEmpty {
            return vehicles
        }

        if let content = String(data: data, encoding: .utf8) {
            return TrashcarCSVLoader.parse(content)
        }
        return []
    }

    private func extractRecords(from object: Any) -> [[String: Any]] {
        if let records = object as? [[String: Any]] {
            return records
        }

        if let dictionary = object as? [String: Any] {
            for key in ["data", "content", "records", "result", "items", "rows"] {
                if let records = dictionary[key] as? [[String: Any]] {
                    return records
                }
                if let nested = dictionary[key] {
                    let records = extractRecords(from: nested)
                    if !records.isEmpty { return records }
                }
            }

            for value in dictionary.values {
                let records = extractRecords(from: value)
                if !records.isEmpty { return records }
            }
        }

        return []
    }

    private func makeVehicle(from record: [String: Any], index: Int) -> TrashVehicle? {
        guard let lineID = stringValue(for: "lineid", in: record),
              let car = stringValue(for: "car", in: record),
              let rawTime = stringValue(for: "time", in: record),
              let reportedAt = Self.date(from: rawTime),
              let location = stringValue(for: "location", in: record),
              let longitude = doubleValue(for: "longitude", in: record),
              let latitude = doubleValue(for: "latitude", in: record) else {
            return nil
        }

        let cityID = stringValue(for: "cityid", in: record) ?? ""
        let cityName = stringValue(for: "cityname", in: record) ?? "未分區"

        return TrashVehicle(
            id: "\(lineID)-\(car)-\(rawTime)-\(index)",
            lineID: lineID,
            car: car,
            reportedAt: reportedAt,
            rawTime: rawTime,
            location: location,
            longitude: longitude,
            latitude: latitude,
            cityID: cityID,
            cityName: cityName
        )
    }

    private func stringValue(for key: String, in record: [String: Any]) -> String? {
        let value = value(for: key, in: record)
        if let string = value as? String {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let number = value as? NSNumber {
            return number.stringValue
        }
        return nil
    }

    private func doubleValue(for key: String, in record: [String: Any]) -> Double? {
        let value = value(for: key, in: record)
        if let double = value as? Double { return double }
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String {
            return Double(string.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    private func value(for key: String, in record: [String: Any]) -> Any? {
        if let value = record[key] { return value }
        let normalizedKey = normalize(key)
        return record.first { normalize($0.key) == normalizedKey }?.value
    }

    private func normalize(_ value: String) -> String {
        value.lowercased().replacingOccurrences(of: "_", with: "")
    }

    private static func date(from rawValue: String) -> Date? {
        for formatter in dateFormatters {
            if let date = formatter.date(from: rawValue) {
                return date
            }
        }
        return nil
    }

    private static let dateFormatters: [DateFormatter] = {
        [
            "yyyy/MM/dd HH:mm:ss",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy/MM/dd HH:mm",
            "yyyy-MM-dd'T'HH:mm:ssZZZZZ"
        ].map { format in
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "zh_TW")
            formatter.timeZone = TimeZone(identifier: "Asia/Taipei")
            formatter.dateFormat = format
            return formatter
        }
    }()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_TW")
        formatter.timeZone = TimeZone(identifier: "Asia/Taipei")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

private extension JSONDecoder {
    static var trashcar: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

private extension JSONEncoder {
    static var trashcar: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}
