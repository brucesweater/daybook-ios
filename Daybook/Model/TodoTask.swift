import Foundation

/// A to-do task. Unlike events, tasks are instants: "assigned 3 days ago" means real elapsed time.
struct TodoTask: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var notes: String
    var assignedAt: Date
    var completedAt: Date?

    var isCompleted: Bool { completedAt != nil }
}

extension TodoTask: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, title, notes, assignedAt, completedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        assignedAt = try container.decode(Date.self, forKey: .assignedAt)
        completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(notes, forKey: .notes)
        try container.encode(assignedAt, forKey: .assignedAt)
        try container.encode(completedAt, forKey: .completedAt) // Writes null while open.
    }
}
