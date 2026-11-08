import Foundation

/// Everything the app stores.
struct DaybookContents: Equatable, Sendable {
    var events: [CalendarEvent] = []
    var tasks: [TodoTask] = []
}

/// The shared version 1 file format, used both on disk and for backups. The website reads and writes the
/// same bytes, so a backup moves freely between the two.
enum DaybookFile {
    static let appName = "Daybook"
    static let version = 1

    enum Failure: Error {
        case notADaybookFile
    }

    /// Reads and validates a file. Anything wrong anywhere throws and nothing is returned, so a bad file
    /// can never partly apply. Unknown fields are ignored, and on duplicate ids the first one wins.
    static func decode(_ data: Data) throws -> DaybookContents {
        // UTF-8 only, the way the website reads a file: another encoding or a broken byte rejects it on both, where
        // left alone the decoder would quietly take UTF-16. UTF-8 JSON can't hold a raw NUL byte, so finding one
        // also catches UTF-16 that has no byte order mark.
        guard !data.contains(0), String(data: data, encoding: .utf8) != nil else { throw Failure.notADaybookFile }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = Timestamp.parse(text) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a timestamp: \(text)")
            }
            return date
        }
        let incoming = try decoder.decode(Incoming.self, from: data)
        guard incoming.app == appName, incoming.version == version else { throw Failure.notADaybookFile }
        return DaybookContents(events: firstOfEachID(incoming.events), tasks: firstOfEachID(incoming.tasks))
    }

    /// Writes a file. Stable key order keeps it pleasant to read and to diff.
    static func encode(_ contents: DaybookContents, exportedAt: Date) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(Timestamp.format(date))
        }
        return try encoder.encode(Outgoing(app: appName, version: version, exportedAt: exportedAt,
                                           events: contents.events, tasks: contents.tasks))
    }

    private struct Incoming: Decodable {
        let app: String
        let version: Int
        let events: [CalendarEvent]
        let tasks: [TodoTask]
    }

    private struct Outgoing: Encodable {
        let app: String
        let version: Int
        let exportedAt: Date
        let events: [CalendarEvent]
        let tasks: [TodoTask]
    }

    private static func firstOfEachID<Item: Identifiable>(_ items: [Item]) -> [Item] where Item.ID == String {
        var seen = Set<String>()
        return items.filter { seen.insert($0.id).inserted }
    }
}
