import Foundation

enum TrashcarCSVLoader {
    static func loadVehicles() -> [TrashVehicle] {
        guard let content = loadCSVContent() else {
            return []
        }

        return parse(content)
    }

    private static func loadCSVContent() -> String? {
        let fileManager = FileManager.default
        let candidateURLs = [
            Bundle.main.url(forResource: "data", withExtension: "csv"),
            Bundle.main.url(forResource: "default", withExtension: "csv"),
            Bundle.main.resourceURL?.appendingPathComponent("data.csv"),
            Bundle.main.resourceURL?.appendingPathComponent("default.csv"),
            Bundle.main.resourceURL?.appendingPathComponent("trashcar/data.csv"),
            Bundle.main.resourceURL?.appendingPathComponent("trashcar/default.csv")
        ].compactMap { $0 }

        for url in candidateURLs where fileManager.fileExists(atPath: url.path) {
            if let content = try? String(contentsOf: url, encoding: .utf8) {
                return content
            }
        }

        return nil
    }

    static func parse(_ content: String) -> [TrashVehicle] {
        let rows = parseRows(content)
        guard rows.count > 1 else { return [] }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_TW")
        formatter.dateFormat = "yyyy/MM/dd HH:mm:ss"

        return rows.dropFirst().enumerated().compactMap { index, row in
            guard row.count >= 8,
                  let longitude = Double(row[4]),
                  let latitude = Double(row[5]),
                  let reportedAt = formatter.date(from: row[2]) else {
                return nil
            }

            return TrashVehicle(
                id: "\(row[1])-\(row[2])-\(index)",
                lineID: row[0],
                car: row[1],
                reportedAt: reportedAt,
                rawTime: row[2],
                location: row[3],
                longitude: longitude,
                latitude: latitude,
                cityID: row[6],
                cityName: row[7]
            )
        }
    }

    private static func parseRows(_ content: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var isInsideQuotes = false
        var iterator = content.makeIterator()

        while let character = iterator.next() {
            switch character {
            case "\"":
                if isInsideQuotes {
                    if let next = iterator.next() {
                        if next == "\"" {
                            field.append(next)
                        } else {
                            isInsideQuotes = false
                            handleCharacterAfterClosingQuote(next, field: &field, row: &row, rows: &rows)
                        }
                    } else {
                        isInsideQuotes = false
                    }
                } else {
                    isInsideQuotes = true
                }
            case "," where !isInsideQuotes:
                row.append(field)
                field = ""
            case "\n" where !isInsideQuotes:
                row.append(field)
                appendRowIfNeeded(row, to: &rows)
                row = []
                field = ""
            case "\r" where !isInsideQuotes:
                continue
            default:
                field.append(character)
            }
        }

        row.append(field)
        appendRowIfNeeded(row, to: &rows)
        return rows
    }

    private static func handleCharacterAfterClosingQuote(
        _ character: Character,
        field: inout String,
        row: inout [String],
        rows: inout [[String]]
    ) {
        switch character {
        case ",":
            row.append(field)
            field = ""
        case "\n":
            row.append(field)
            appendRowIfNeeded(row, to: &rows)
            row = []
            field = ""
        case "\r":
            break
        default:
            field.append(character)
        }
    }

    private static func appendRowIfNeeded(_ row: [String], to rows: inout [[String]]) {
        if row.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            rows.append(row)
        }
    }
}
