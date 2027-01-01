import SwiftUI
import UniformTypeIdentifiers
import KitCore

struct BackupView: View {
    @EnvironmentObject private var shop: Store
    @State private var document: BookFile?
    @State private var exporting = false
    @State private var importing = false
    @State private var candidate: Notebook?
    @State private var status = ""
    @State private var confirming = false

    var body: some View {
        PageBody {
            VStack(alignment: .leading, spacing: 12) {
                Heading("本机资料")
                Text(summary(shop.book)).font(.title3.bold()).accessibilityIdentifier("backup.summary")
                Text("备份包含照片、记录和清单，文件未加密。请选择可信的保存位置。")
                    .font(.subheadline).foregroundStyle(Color.muted)
                Button {
                    do {
                        document = BookFile(try shop.book.encoded())
                        exporting = true
                    } catch { shop.error = s("无法生成备份。") }
                } label: { Label("导出备份", systemImage: "square.and.arrow.up") }
                    .buttonStyle(ActionStyle()).disabled(shop.locked).accessibilityIdentifier("backup.export")
            }.panel()
            VStack(alignment: .leading, spacing: 12) {
                Heading("从文件恢复")
                Text("先检查文件。确认后替换本机全部套件并清除旧提醒，建议先导出当前备份。")
                    .font(.subheadline).foregroundStyle(Color.muted)
                Button { importing = true } label: {
                    Label("选择备份文件", systemImage: "folder")
                }.buttonStyle(ActionStyle(primary: false)).accessibilityIdentifier("backup.import")
                if let candidate {
                    Text(summary(candidate)).font(.headline)
                    ForEach(candidate.kits.prefix(5)) { kit in Text(kit.name).font(.subheadline) }
                    Button("替换本机资料", role: .destructive) { confirming = true }.frame(minHeight: 44)
                }
            }.panel()
            if !status.isEmpty { Text(status).foregroundStyle(Color.marine) }
        }
        .navTitle(s("备份与恢复"))
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "KitLog-backup") { result in
            switch result {
            case .success: status = s("备份已导出")
            case .failure(let error): report(error)
            }
            document = nil
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            candidate = nil
            status = ""
            do {
                let url = try result.get()
                shop.busy = true
                Task { @MainActor in
                    defer { shop.busy = false }
                    do {
                        candidate = try await Task.detached(priority: .userInitiated) {
                            let scoped = url.startAccessingSecurityScopedResource()
                            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                            let data = try Data(contentsOf: url, options: [.mappedIfSafe])
                            return try Notebook.decode(data, photoOK: { Photo.image($0, size: 32) != nil })
                        }.value
                    } catch { shop.error = s("备份损坏或版本不兼容，本机资料未改变。") }
                }
            } catch { report(error) }
        }
        .confirmationDialog(s("替换全部套件并清除旧提醒？"), isPresented: $confirming, titleVisibility: .visible) {
            Button("确认恢复", role: .destructive) {
                if let candidate, shop.restore(candidate) { shop.home() }
            }
        }
    }

    private func report(_ error: Error) {
        if (error as NSError).code != NSUserCancelledError { shop.error = error.localizedDescription }
    }

    private func summary(_ book: Notebook) -> String {
        let n = book.kits.reduce(0) { $0 + $1.entries.count }
        return String(format: s("%d 套模型"), book.kits.count) + "  ·  " + countText(n)
    }
}
