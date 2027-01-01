import SwiftUI
import KitCore
import ImageIO
import UniformTypeIdentifiers
import UserNotifications

func s(_ key: String) -> String { NSLocalizedString(key, comment: "") }
func trim(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
func countText(_ n: Int) -> String { String(format: s("%d 条记录"), n) }
func lengthText(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(0...2))) + " mm"
}
func deltaText(_ value: Double) -> String { (value > 0 ? "+" : "") + lengthText(value) }
func shortDay(_ date: Date) -> String { date.formatted(date: .abbreviated, time: .omitted) }
func minutesText(_ count: Int) -> String { "\(count) " + s("分钟") }

extension Stage {
    var title: String {
        switch self {
        case .waiting: return s("待开工")
        case .active: return s("制作中")
        case .finished: return s("已完成")
        }
    }
}

enum Photo {
    static func image(_ data: Data?, size: Int = 1100) -> UIImage? {
        guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: size,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }

    static func pack(_ data: Data) -> Data? {
        image(data, size: 1600)?.jpegData(compressionQuality: 0.84)
    }
}

struct BookFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw BackupError.invalid }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

@MainActor
final class Store: ObservableObject {
    @Published var path: [Page] = []
    func home() { path.removeAll() }
    @Published private(set) var book = Notebook()
    @Published private(set) var previous: Notebook?
    @Published private(set) var recentPhoto: UUID?
    @Published private(set) var locked = false
    @Published var message: String?
    @Published var error: String?
    @Published var busy = false
    let testing: Bool
    private let file: NotebookFile

    var kit: Kit? { book.current }

    init() {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        file = NotebookFile(url: root.appendingPathComponent("KitLog-v1.json"))
        #if DEBUG
        testing = ProcessInfo.processInfo.arguments.contains("-KitLogScreenshots")
        #else
        testing = false
        #endif
        if testing {
            let arguments = ProcessInfo.processInfo.arguments
            let n = arguments.contains("-two") ? 2 : (arguments.contains("-three") ? 3 : 6)
            book = Notebook(kits: [Demo.kit(count: n)])
        } else {
            load()
        }
    }

    func load() {
        do {
            if file.exists {
                book = try file.load { Photo.image($0, size: 24) != nil }
            } else {
                let fresh = Notebook(kits: [Demo.kit()])
                try file.save(fresh)
                book = fresh
            }
            locked = false
            error = nil
        } catch {
            locked = true
            self.error = s("本机记录无法读取，已停止写入。可重试或从备份恢复。")
        }
    }

    @discardableResult
    func commit(_ newBook: Notebook, notice: String? = nil, restoring: Bool = false) -> Bool {
        guard !locked || restoring else { return false }
        do {
            if testing {
                _ = try newBook.encoded()
            } else {
                try file.save(newBook, preserveUnreadable: locked && restoring)
            }
            previous = notice != nil && !locked ? book : nil
            recentPhoto = nil
            book = newBook
            locked = false
            message = notice
            return true
        } catch {
            self.error = s("写入失败，原记录未改变。请检查可用空间。")
            return false
        }
    }

    @discardableResult
    func put(_ kit: Kit, notice: String? = nil) -> Bool {
        var copy = book
        copy.put(kit)
        return commit(copy, notice: notice)
    }

    @discardableResult
    func update(_ notice: String? = nil, _ change: (inout Kit) -> Void) -> Bool {
        guard var current = kit else { return false }
        change(&current)
        return put(current, notice: notice)
    }

    func undo() {
        if let previous { commit(previous) }
    }

    func clearNotice() {
        previous = nil
        message = nil
        recentPhoto = nil
    }

    func importPhoto(_ original: Data?, to id: UUID, part: String) {
        guard let original, let jpeg = Photo.pack(original) else {
            error = s("无法读取照片，请改选本机图片。")
            return
        }
        savePhoto(jpeg, to: id, part: part)
    }

    func savePhoto(_ data: Data, to id: UUID, part: String) {
        guard kit?.id == id else {
            error = s("套件已切换，请重新选择照片。")
            return
        }
        let entry = Entry(part: part, photo: data)
        if update(s("已记下照片"), { $0.save(entry) }) { recentPhoto = entry.id }
    }

    func restore(_ value: Notebook) -> Bool {
        let success = commit(value, notice: s("已恢复备份"), restoring: true)
        if success && !testing { UNUserNotificationCenter.current().removeAllPendingNotificationRequests() }
        return success
    }
}
