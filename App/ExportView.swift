import SwiftUI
import UIKit
import KitCore
import ImageIO
import UniformTypeIdentifiers

private enum Output: CaseIterable {
    case focus, all, animation
    var title: String {
        switch self {
        case .focus: return s("当前部位")
        case .all: return s("对比长图")
        case .animation: return "GIF"
        }
    }
}

struct ExportView: View {
    @EnvironmentObject private var shop: Store
    let kit: Kit
    @State private var mode: Output = .focus
    @State private var page = 0
    @State private var preview: UIImage?
    @State private var output: URL?
    @State private var preparing = false
    private let batch = 5
    private var pages: Int { max(1, (kit.pairs.count + batch - 1) / batch) }
    private var frames: [Entry] { kit.photos(kit.focus) }
    private var canRender: Bool {
        switch mode {
        case .focus: return !frames.isEmpty
        case .all: return !kit.pairs.isEmpty
        case .animation: return frames.count > 1
        }
    }

    var body: some View {
        PageBody {
            Picker(s("出图"), selection: $mode) {
                ForEach(Output.allCases, id: \.self) { value in Text(value.title).tag(value) }
            }.pickerStyle(.segmented).accessibilityIdentifier("export.mode").disabled(preparing)
            if mode == .all && pages > 1 {
                HStack {
                    Button("上一页") { page -= 1 }.disabled(page == 0)
                    Spacer()
                    Text("\(page + 1) / \(pages)").monospacedDigit()
                    Spacer()
                    Button("下一页") { page += 1 }.disabled(page == pages - 1)
                }.disabled(preparing)
            }
            if !canRender {
                Prompt(icon: "photo.stack", title: "照片还不够", detail: "单张可出进度卡，同一部位有两张后可导出对比图和动图。")
            } else {
                if mode == .animation {
                    Text(s("按拍摄时间排列，预览显示首帧。") + " " + String(format: s("%d 张照片"), frames.count))
                        .font(.subheadline).foregroundStyle(Color.muted)
                } else if mode == .all {
                    Text("每页最多五组，仅收录前后照齐全的部位。")
                        .font(.subheadline).foregroundStyle(Color.muted)
                }
                if let preview {
                    Image(uiImage: preview).resizable().scaledToFit().frame(maxWidth: 570)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.10), radius: 9, y: 4)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(s("出图预览")).accessibilityIdentifier("export.preview")
                }
                if preparing { ProgressView().frame(maxWidth: .infinity) }
            }
        }
        .navTitle(s("出图"))
        .safeAreaInset(edge: .bottom) {
            if let output, !preparing {
                ShareLink(item: output) {
                    Label(s("分享或存储") + (mode == .animation ? " GIF" : " PNG"), systemImage: "square.and.arrow.up")
                }.buttonStyle(ActionStyle()).accessibilityIdentifier("export.share").dock()
            }
        }
        .onAppear { render() }
        .onChange(of: mode) { _, _ in
            if page == 0 { render() } else { page = 0 }
        }
        .onChange(of: page) { _, _ in render() }
    }

    private func render() {
        preview = nil
        output = nil
        guard canRender else { return }
        let ext = mode == .animation ? "gif" : "png"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("KitLog-\(UUID().uuidString).\(ext)")
        if mode == .animation {
            let photos = frames
            preview = Photo.image(photos.first?.photo)
            preparing = true
            Task { @MainActor in
                defer { preparing = false }
                do {
                    try await Task.detached(priority: .userInitiated) {
                        try PlateMaker.gif(photos, url: url)
                    }.value
                    output = url
                } catch { shop.error = s("无法出图，请检查空间后重试。") }
            }
            return
        }

        let pairs: [Pair]
        if mode == .all {
            pairs = Array(kit.pairs.dropFirst(page * batch).prefix(batch))
        } else {
            pairs = kit.pair(kit.focus).map { [$0] } ?? []
        }
        do {
            let image = PlateMaker.plate(kit: kit, pairs: pairs, single: frames.last, page: page + 1,
                                         pages: mode == .all ? pages : 1)
            guard let data = image.pngData() else { throw BackupError.invalid }
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            preview = image
            output = url
        } catch { shop.error = s("无法出图，请检查空间后重试。") }
    }
}

enum PlateMaker {
    static func plate(kit: Kit, pairs: [Pair], single: Entry?, page: Int, pages: Int) -> UIImage {
        let width: CGFloat = 1080
        let height: CGFloat = pairs.isEmpty ? 1160 : 294 + CGFloat(pairs.count) * 590
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: width, height: height)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let g = context.cgContext
            let ink = UIColor(red: 0.06, green: 0.18, blue: 0.19, alpha: 1)
            let teal = UIColor(red: 0, green: 0.39, blue: 0.35, alpha: 1)
            func label(_ text: String, _ x: CGFloat, _ y: CGFloat, _ maxWidth: CGFloat,
                       _ pointSize: CGFloat, _ color: UIColor, _ weight: UIFont.Weight = .medium) {
                let paragraph = NSMutableParagraphStyle()
                paragraph.lineBreakMode = .byTruncatingTail
                let safe = text.replacingOccurrences(of: "\n", with: " ")
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: pointSize, weight: weight),
                    .foregroundColor: color, .paragraphStyle: paragraph
                ]
                (safe as NSString).draw(in: CGRect(x: x, y: y, width: maxWidth, height: pointSize * 1.45),
                                        withAttributes: attributes)
            }
            func draw(_ entry: Entry, _ box: CGRect) {
                guard let image = Photo.image(entry.photo, size: 1100) else { return }
                let factor = min(box.width / image.size.width, box.height / image.size.height)
                let w = image.size.width * factor, h = image.size.height * factor
                g.saveGState()
                UIBezierPath(roundedRect: box, cornerRadius: 18).addClip()
                g.setFillColor(ink.cgColor)
                g.fill(box)
                image.draw(in: CGRect(x: box.midX - w/2, y: box.midY - h/2, width: w, height: h))
                g.restoreGState()
            }
            g.setFillColor(UIColor(red: 0.97, green: 0.97, blue: 0.94, alpha: 1).cgColor)
            g.fill(CGRect(origin: .zero, size: size))
            label("KITLOG    /    " + kit.scale, 52, 46, 780, 29, teal, .bold)
            label("\(page) / \(pages)", 886, 46, 158, 29, teal)
            label(kit.name, 52, 99, 976, 59, ink, .bold)
            if pairs.isEmpty, let single {
                label(single.part, 52, 214, 965, 40, teal, .bold)
                draw(single, CGRect(x: 52, y: 298, width: 976, height: 678))
                label(shortDay(single.date), 52, 1006, 920, 31, ink)
                label(single.memo, 52, 1061, 966, 32, ink)
            }
            for (i, pair) in pairs.enumerated() {
                let y = 219 + CGFloat(i) * 590
                label(pair.id, 52, y, 610, 40, ink, .bold)
                if let delta = pair.change { label(deltaText(delta), 694, y, 340, 38, teal, .bold) }
                for (j, entry) in [pair.before, pair.after].enumerated() {
                    let x: CGFloat = j == 0 ? 52 : 554
                    draw(entry, CGRect(x: x, y: y + 74, width: 474, height: 348))
                    label(s(j == 0 ? "改前" : "改后") + "  ·  " + shortDay(entry.date), x, y + 444, 474, 29, ink)
                    if let mm = entry.mm { label(lengthText(mm), x, y + 488, 474, 31, teal) }
                }
            }
        }
    }

    static func gif(_ frames: [Entry], url: URL) throws {
        guard frames.count > 1, let writer = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.gif.identifier as CFString, frames.count, nil) else { throw BackupError.invalid }
        let options: [CFString: Any] = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
        CGImageDestinationSetProperties(writer, options as CFDictionary)
        let frameOptions: [CFString: Any] = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.85]]
        for entry in frames {
            try autoreleasepool {
                guard let source = Photo.image(entry.photo, size: 720)?.cgImage,
                      let bitmap = CGContext(data: nil, width: 720, height: 720, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw BackupError.invalid }
                bitmap.setFillColor(red: 0.06, green: 0.17, blue: 0.19, alpha: 1)
                bitmap.fill(CGRect(x: 0, y: 0, width: 720, height: 720))
                let scale = 720 / CGFloat(max(source.width, source.height))
                let w = CGFloat(source.width) * scale, h = CGFloat(source.height) * scale
                bitmap.draw(source, in: CGRect(x: (720-w)/2, y: (720-h)/2, width: w, height: h))
                guard let frame = bitmap.makeImage() else { throw BackupError.invalid }
                CGImageDestinationAddImage(writer, frame, frameOptions as CFDictionary)
            }
        }
        guard CGImageDestinationFinalize(writer) else { throw BackupError.invalid }
    }
}
