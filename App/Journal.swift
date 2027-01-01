import SwiftUI
import KitCore
import PhotosUI

struct Journal: View {
    let kit: Kit
    @State private var selected: String?
    @State private var search = ""
    private var entries: [Entry] {
        kit.entries.reversed().filter {
            (selected == nil || $0.part == selected) &&
                (search.isEmpty || [$0.part, $0.memo, $0.paint, $0.next ?? ""].joined(separator: " ").localizedCaseInsensitiveContains(search))
        }
    }
    var body: some View {
        PageBody {
            HStack {
                Menu {
                    Button("全部") { selected = nil }
                    ForEach(kit.parts, id: \.self) { part in Button(part) { selected = part } }
                } label: {
                    Label(selected ?? s("全部"), systemImage: "line.3.horizontal.decrease.circle")
                        .frame(minHeight: 44)
                }.accessibilityIdentifier("journal.filter")
                Spacer()
                Text(countText(entries.count)).foregroundStyle(Color.muted)
            }
            ForEach(entries) { item in
                NavigationLink(value: Page.editor(item.id)) {
                    VStack(alignment: .leading, spacing: 6) {
                        LogRow(entry: item)
                        if !item.paint.isEmpty { Label(item.paint, systemImage: "paintpalette").font(.subheadline) }
                        if let next = item.next, !next.isEmpty {
                            Label(next, systemImage: "arrow.turn.down.right").font(.subheadline).foregroundStyle(Color.marine)
                        }
                    }
                }.buttonStyle(.plain)
                    .accessibilityLabel([item.part, shortDay(item.date), item.memo, item.paint, item.next ?? ""]
                        .filter { !$0.isEmpty }.joined(separator: ", "))
                    .accessibilityIdentifier("journal.entry")
            }
            if entries.isEmpty {
                Prompt(icon: "clock", title: "没有匹配的记录", detail: "例如，先给船壳拍张试合照，下次选同一部位就能看到变化。")
            }
        }
        .navTitle(s("时间线"))
        .searchable(text: $search, prompt: "部位、备注或配色")
        .safeAreaInset(edge: .bottom) {
            NavigationLink(value: Page.editor(nil)) { Label("写记录", systemImage: "plus") }
                .buttonStyle(ActionStyle()).dock()
        }
    }
}

struct Editor: View {
    @EnvironmentObject private var shop: Store
    let kit: Kit
    let editing: Bool
    @State private var draft: Entry
    @State private var minutes: String
    @State private var millimeters: String
    @State private var plan: String
    @State private var selection: PhotosPickerItem?
    @State private var deleting = false
    @State private var showPhoto = false
    private let initialPlan: String

    init(kit: Kit, entry: Entry?) {
        self.kit = kit
        editing = entry != nil
        let value = entry ?? Entry(part: kit.focus)
        _draft = State(initialValue: value)
        _minutes = State(initialValue: value.minutes == 0 ? "" : String(value.minutes))
        _millimeters = State(initialValue: value.mm.map { String($0) } ?? "")
        let original = value.next ?? (entry == nil || entry?.id == kit.entries.last?.id ? kit.plan : "")
        initialPlan = original
        _plan = State(initialValue: original)
    }

    private var length: Double? { Double(trim(millimeters).replacingOccurrences(of: ",", with: ".")) }
    private var valid: Bool {
        let m = trim(minutes)
        let goodTime = m.isEmpty || (0...1440).contains(Int(m) ?? -1)
        let goodLength = trim(millimeters).isEmpty || (0...100000).contains(length ?? -1)
        let content = draft.photo != nil || !trim(draft.memo).isEmpty || trim(plan) != initialPlan ||
            !trim(draft.paint).isEmpty || length != nil || (Int(m) ?? 0) > 0 || editing
        return !trim(draft.part).isEmpty && goodTime && goodLength && content && !shop.busy
    }

    var body: some View {
        PageBody {
            photo
            details
            measurements
            if editing {
                Button(role: .destructive) { deleting = true } label: {
                    Label("删除这条记录", systemImage: "trash").frame(minHeight: 44)
                }
            }
        }
        .navTitle(s(editing ? "修改记录" : "写记录"))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { save() }.disabled(!valid).accessibilityIdentifier("entry.save")
            }
        }
        .confirmationDialog(s("删除这条记录？"), isPresented: $deleting, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                if shop.update(s("已删除记录"), { $0.remove(draft.id) }) { shop.home() }
            }
        }
        .onChange(of: selection) { _, item in
            guard let item else { return }
            shop.busy = true
            Task { @MainActor in
                defer { selection = nil; shop.busy = false }
                do {
                    guard let data = try await item.loadTransferable(type: Data.self),
                          let result = Photo.pack(data) else { throw BackupError.invalid }
                    draft.photo = result
                } catch { shop.error = s("无法读取照片，请改选本机图片。") }
            }
        }
        .sheet(isPresented: $showPhoto) {
            NavigationStack {
                if let picture = Photo.image(draft.photo, size: 1600) {
                    Image(uiImage: picture).resizable().scaledToFit()
                        .toolbar { Button("关闭") { showPhoto = false } }
                }
            }
        }
    }

    private var photo: some View {
        VStack(spacing: 10) {
            if draft.photo != nil {
                Button { showPhoto = true } label: {
                    FrameImage(data: draft.photo, height: 195)
                }.accessibilityLabel("查看大图")
            }
            PhotosPicker(selection: $selection, matching: .images) {
                Label(s(draft.photo == nil ? "添加照片" : "更换照片"), systemImage: "photo")
            }.buttonStyle(ActionStyle(primary: false))
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TextField("部位", text: $draft.part).field().accessibilityIdentifier("entry.part")
                Menu {
                    ForEach(kit.parts, id: \.self) { part in Button(part) { draft.part = part } }
                } label: {
                    Image(systemName: "list.bullet").frame(width: 44, height: 44)
                }.accessibilityLabel("选择部位")
            }
            DatePicker(s("记录时间"), selection: $draft.date, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
            TextField("做了什么", text: $draft.memo, axis: .vertical)
                .lineLimit(2...8).autocorrectionDisabled().field().accessibilityIdentifier("entry.memo")
            Label("下一步", systemImage: "arrow.turn.down.right").font(.headline).foregroundStyle(Color.marine)
            TextField("写下下次要做的事", text: $plan, axis: .vertical)
                .lineLimit(1...5).autocorrectionDisabled().field().accessibilityIdentifier("entry.plan")
        }.panel()
    }

    private var measurements: some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading("制作细节")
            TextField("配色与稀释比", text: $draft.paint, axis: .vertical).lineLimit(1...6).field()
            HStack {
                TextField("分钟", text: $minutes).keyboardType(.numberPad).field()
                TextField("尺寸 (mm)", text: $millimeters).keyboardType(.decimalPad).field()
            }
            Text("可留空。工时 0–1440 分钟，尺寸 0–100000 mm。")
                .font(.caption).foregroundStyle(Color.muted)
        }.panel()
    }

    private func save() {
        guard valid else { return }
        draft.part = trim(draft.part)
        draft.memo = trim(draft.memo)
        draft.paint = trim(draft.paint)
        draft.mm = length
        draft.minutes = Int(trim(minutes)) ?? 0
        if trim(plan) != initialPlan { draft.next = trim(plan) }
        if shop.update(s("记录已保存"), { $0.save(draft) }) { shop.home() }
    }
}
