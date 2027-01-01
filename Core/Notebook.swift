import Foundation

public enum Stage: String, Codable, CaseIterable {
    case waiting, active, finished
}

public struct Step: Identifiable, Codable, Equatable {
    public let id: UUID
    public var title: String
    public var done: Bool

    public init(_ title: String, done: Bool = false) {
        id = UUID()
        self.title = title
        self.done = done
    }
}

public struct Entry: Identifiable, Codable, Equatable {
    public let id: UUID
    public var date: Date
    public var part: String
    public var photo: Data?
    public var memo: String
    public var next: String?
    public var minutes: Int
    public var paint: String
    public var mm: Double?

    public init(part: String, date: Date = Date(), photo: Data? = nil, memo: String = "",
                next: String? = nil, minutes: Int = 0, paint: String = "", mm: Double? = nil) {
        id = UUID()
        self.part = part
        self.date = date
        self.photo = photo
        self.memo = memo
        self.next = next
        self.minutes = minutes
        self.paint = paint
        self.mm = mm
    }
}

public struct Pair: Identifiable {
    public var id: String { before.part }
    public let before: Entry
    public let after: Entry
    public var change: Double? {
        guard let a = before.mm, let b = after.mm else { return nil }
        return b - a
    }
}

public struct Kit: Identifiable, Codable, Equatable {
    public let id: UUID
    public var name: String
    public var scale: String
    public var stage: Stage
    public var focus: String
    public var isExample: Bool
    public private(set) var plannedParts: [String]
    public var steps: [Step]
    public private(set) var entries: [Entry]
    public private(set) var pins: [String: UUID]

    public init(name: String, scale: String = "", focus: String, stage: Stage = .waiting) {
        id = UUID()
        self.name = name
        self.scale = scale
        self.stage = stage
        self.focus = focus
        isExample = false
        plannedParts = [focus]
        steps = []
        entries = []
        pins = [:]
    }

    public var totalMinutes: Int { entries.reduce(0) { $0 + $1.minutes } }
    public var plan: String { entries.reversed().compactMap(\.next).first ?? "" }
    public var doneCount: Int { steps.filter(\.done).count }

    public var parts: [String] {
        var seen = Set<String>()
        return ([focus] + entries.reversed().map(\.part) + plannedParts).filter { seen.insert($0).inserted }
    }

    public mutating func selectPart(_ rawName: String) {
        let part = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !part.isEmpty else { return }
        if !plannedParts.contains(part) { plannedParts.append(part) }
        focus = part
    }

    public mutating func removeEmptyPart(_ name: String) {
        guard !entries.contains(where: { $0.part == name }),
              let replacement = parts.first(where: { $0 != name }) else { return }
        plannedParts.removeAll { $0 == name }
        if focus == name { focus = replacement }
    }

    public func photos(_ part: String) -> [Entry] {
        entries.filter { $0.part == part && $0.photo != nil }
    }

    public func pair(_ part: String) -> Pair? {
        let frames = photos(part)
        guard frames.count > 1, let last = frames.last,
              let first = frames.first(where: { $0.id == pins[part] }) ?? frames.first,
              first.id != last.id else { return nil }
        return Pair(before: first, after: last)
    }

    public var pairs: [Pair] { parts.compactMap { pair($0) } }
    public var missing: [String] { parts.filter { photos($0).count < 2 } }

    @discardableResult
    public mutating func pin(_ id: UUID?, for part: String) -> Bool {
        if let id, !photos(part).dropLast().contains(where: { $0.id == id }) { return false }
        pins[part] = id
        return true
    }

    public mutating func save(_ entry: Entry) {
        if let index = entries.firstIndex(where: { $0.id == entry.id }) {
            entries[index] = entry
        } else {
            entries.append(entry)
            if stage == .waiting { stage = .active }
        }
        entries.sort { $0.date < $1.date }
        focus = entry.part
        cleanPins()
    }

    public mutating func remove(_ id: UUID) {
        entries.removeAll { $0.id == id }
        cleanPins()
    }

    private mutating func cleanPins() {
        for (part, id) in pins where !photos(part).dropLast().contains(where: { $0.id == id }) {
            pins[part] = nil
        }
    }
}

public enum BackupError: Error { case invalid, unsupported }

public struct Notebook: Codable, Equatable {
    public let version: Int
    public var kits: [Kit]
    public var selected: UUID?

    public init(kits: [Kit] = []) {
        version = 1
        self.kits = kits
        selected = kits.first?.id
    }

    public var current: Kit? { kits.first { $0.id == selected } }

    public mutating func put(_ kit: Kit) {
        if let index = kits.firstIndex(where: { $0.id == kit.id }) {
            kits[index] = kit
        } else {
            kits.insert(kit, at: 0)
        }
        selected = kit.id
    }

    public mutating func delete(_ id: UUID) {
        kits.removeAll { $0.id == id }
        if selected == id { selected = kits.first?.id }
    }

    public func validated(photoOK: (Data) -> Bool = { !$0.isEmpty }) throws -> Notebook {
        guard version == 1 else { throw BackupError.unsupported }
        guard (selected == nil && kits.isEmpty) || current != nil else { throw BackupError.invalid }
        var ids = Set<UUID>()
        func good(_ s: String) -> Bool { !s.isEmpty && s == s.trimmingCharacters(in: .whitespacesAndNewlines) }
        for kit in kits {
            guard ids.insert(kit.id).inserted, good(kit.name), good(kit.focus) else { throw BackupError.invalid }
            guard Set(kit.plannedParts).count == kit.plannedParts.count,
                  kit.plannedParts.allSatisfy(good) else { throw BackupError.invalid }
            for step in kit.steps {
                guard ids.insert(step.id).inserted, good(step.title) else { throw BackupError.invalid }
            }
            var last = Date.distantPast
            for entry in kit.entries {
                guard ids.insert(entry.id).inserted, good(entry.part),
                      entry.date >= last, entry.date <= Date.distantFuture,
                      (0...1440).contains(entry.minutes),
                      entry.mm.map({ (0...100000).contains($0) }) ?? true,
                      entry.photo.map(photoOK) ?? true else { throw BackupError.invalid }
                last = entry.date
            }
            for (part, id) in kit.pins {
                guard kit.photos(part).dropLast().contains(where: { $0.id == id }) else { throw BackupError.invalid }
            }
        }
        return self
    }

    public func encoded() throws -> Data { try JSONEncoder().encode(validated()) }

    public static func decode(_ data: Data, photoOK: (Data) -> Bool = { !$0.isEmpty }) throws -> Notebook {
        try JSONDecoder().decode(Notebook.self, from: data).validated(photoOK: photoOK)
    }
}
