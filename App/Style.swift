import SwiftUI
import KitCore

extension Color {
    static func adaptive(_ light: Int, _ dark: Int) -> Color {
        Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }
    static let mat = adaptive(0xF3F3ED, 0x101919)
    static let sheetPaper = adaptive(0xFFFFFF, 0x1C2A2B)
    static let marine = adaptive(0x00665E, 0x77DBC9)
    static let onMarine = adaptive(0xFFFFFF, 0x082825)
    static let graphite = adaptive(0x152D30, 0xEFF5F1)
    static let muted = adaptive(0x526564, 0xB1C3C0)
    static let brass = adaptive(0x8E480A, 0xFFBD77)
}

extension View {
    func panel(_ padding: CGFloat = 16) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.sheetPaper, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
    func field() -> some View {
        self.padding(.horizontal, 14).frame(minHeight: 50)
            .background(Color.mat, in: RoundedRectangle(cornerRadius: 12))
    }
    func dock() -> some View {
        self.frame(maxWidth: 780).padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: .infinity).background(.regularMaterial)
    }
    func navTitle(_ title: String) -> some View {
        self.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
}

struct PageBody<Content: View>: View {
    let content: Content
    init(@ViewBuilder _ body: () -> Content) { content = body() }
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) { content }
                .padding(.horizontal, 18).padding(.vertical, 14).frame(maxWidth: 800)
                .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Color.mat)
    }
}

struct ActionStyle: ButtonStyle {
    var primary = true
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline)
            .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(primary ? Color.onMarine : Color.marine)
            .background(primary ? Color.marine : Color.sheetPaper, in: RoundedRectangle(cornerRadius: 15))
            .opacity(!enabled ? 0.45 : (configuration.isPressed ? 0.7 : 1))
            .contentShape(Rectangle())
    }
}

struct Heading: View {
    let text: String
    var trailing: String = ""
    init(_ key: String, _ trailing: String = "") { text = s(key); self.trailing = trailing }
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.title3.bold()).foregroundStyle(Color.graphite)
            Spacer()
            if !trailing.isEmpty { Text(trailing).font(.subheadline.monospacedDigit()).foregroundStyle(Color.muted) }
        }
    }
}

struct FrameImage: View {
    let data: Data?
    var height: CGFloat = 140
    var body: some View {
        ZStack {
            Color.black.opacity(0.065)
            if let photo = Photo.image(data, size: height <= 80 ? 200 : 900) {
                Image(uiImage: photo).resizable().scaledToFit()
            } else {
                Image(systemName: "photo").font(.title2).foregroundStyle(Color.muted)
            }
        }
        .frame(maxWidth: .infinity).frame(height: height).clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityHidden(true)
    }
}

struct PairStrip: View {
    let first: Entry?
    let last: Entry?
    @Environment(\.horizontalSizeClass) private var size
    var body: some View {
        HStack(spacing: 8) {
            frame(s("改前"), first)
            frame(s("改后"), last)
        }
    }
    private func frame(_ title: String, _ entry: Entry?) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            FrameImage(data: entry?.photo, height: size == .regular ? 215 : 120)
            Text(title).font(.subheadline.weight(.semibold))
            Text(entry.map { shortDay($0.date) } ?? s("待补拍")).font(.caption).foregroundStyle(Color.muted)
            if let mm = entry?.mm { Text(lengthText(mm)).font(.caption.monospacedDigit()) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct LogRow: View {
    let entry: Entry
    var body: some View {
        HStack(spacing: 12) {
            FrameImage(data: entry.photo, height: 64).frame(width: 78)
            VStack(alignment: .leading, spacing: 5) {
                Text(entry.part).font(.headline)
                if !entry.memo.isEmpty { Text(entry.memo).font(.subheadline).lineLimit(2) }
                Text(shortDay(entry.date) + (entry.minutes > 0 ? "  ·  " + minutesText(entry.minutes) : ""))
                    .font(.caption).foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.muted)
        }.panel(12)
    }
}

struct Prompt: View {
    let icon: String
    let title: String
    let detail: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.largeTitle).foregroundStyle(Color.marine)
            Text(s(title)).font(.headline)
            Text(s(detail)).font(.subheadline).foregroundStyle(Color.muted)
        }.multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 26).panel()
    }
}
