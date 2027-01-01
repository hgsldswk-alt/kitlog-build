import Foundation

public struct NotebookFile {
    public let url: URL
    public init(url: URL) { self.url = url }
    public var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    public func load(photoOK: (Data) -> Bool) throws -> Notebook {
        let bytes = try Data(contentsOf: url, options: [.mappedIfSafe])
        return try Notebook.decode(bytes, photoOK: photoOK)
    }

    public func save(_ notebook: Notebook, preserveUnreadable: Bool = false) throws {
        let bytes = try notebook.encoded()
        let parent = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        if preserveUnreadable && exists {
            let rescue = parent.appendingPathComponent("unreadable-\(UUID().uuidString).json")
            try FileManager.default.copyItem(at: url, to: rescue)
        }
        try bytes.write(to: url, options: [.atomic, .completeFileProtection])
    }
}
