import SwiftUI
import KitCore
import UserNotifications

struct Shelf: View {
    @EnvironmentObject private var shop: Store
    @State private var search = ""
    @State private var filter: Stage?
    private var matches: [Kit] {
        shop.book.kits.filter {
            (filter == nil || filter == $0.stage) &&
            (search.isEmpty || ($0.name + " " + $0.scale).localizedCaseInsensitiveContains(search))
        }
    }
    var body: some View {
        PageBody {
            Picker(s("状态"), selection: $filter) {
                Text("全部").tag(Optional<Stage>.none)
                ForEach(Stage.allCases, id: \.self) { stage in Text(stage.title).tag(Optional(stage)) }
            }.pickerStyle(.segmented)
            if matches.isEmpty {
                Prompt(icon: "tray", title: "没有符合条件的套件", detail: "试试清除筛选，或新建一套港口拖船。")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 275), spacing: 14)], spacing: 14) {
                ForEach(matches) { kit in
                    Button {
                        if shop.put(kit) { shop.home() }
                    } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            FrameImage(data: kit.entries.last(where: { $0.photo != nil })?.photo, height: 155)
                            HStack {
                                Text(kit.name).font(.title3.bold())
                                Spacer()
                                if shop.kit?.id == kit.id { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.marine) }
                            }
                            Text([kit.stage.title, kit.scale, countText(kit.entries.count)].filter { !$0.isEmpty }.joined(separator: "  ·  "))
                                .font(.subheadline).foregroundStyle(Color.muted)
                            if !kit.plan.isEmpty { Label(kit.plan, systemImage: "arrow.turn.down.right").font(.subheadline).lineLimit(2) }
                        }.panel()
                    }.buttonStyle(.plain).accessibilityIdentifier("shelf.kit")
                }
            }
        }
        .searchable(text: $search, prompt: "名称或比例")
        .navTitle(s("套件架"))
        .safeAreaInset(edge: .bottom) {
            NavigationLink(value: Page.create) { Label("新建套件", systemImage: "plus") }
                .buttonStyle(ActionStyle()).accessibilityIdentifier("shelf.new").dock()
        }
    }
}

struct KitForm: View {
    @EnvironmentObject private var shop: Store
    private let existing: Bool
    @State private var draft: Kit
    @State private var deleting = false
    init(kit: Kit?) {
        existing = kit != nil
        _draft = State(initialValue: kit ?? Kit(name: "", focus: s("整体")))
    }
    var body: some View {
        PageBody {
            VStack(alignment: .leading, spacing: 14) {
                Heading("套件名称")
                TextField("例如，北岬号", text: $draft.name).autocorrectionDisabled().field().accessibilityIdentifier("kit.name")
                Heading("比例")
                TextField("1:72", text: $draft.scale).field()
                Heading("当前部位")
                TextField("例如，船尾", text: $draft.focus).field()
                Heading("状态")
                Picker(s("状态"), selection: $draft.stage) {
                    ForEach(Stage.allCases, id: \.self) { stage in Text(stage.title).tag(stage) }
                }.pickerStyle(.segmented)
            }.panel()
            if existing {
                Button(role: .destructive) { deleting = true } label: {
                    Label("删除此套件", systemImage: "trash").frame(minHeight: 44)
                }
            }
        }
        .navTitle(s(existing ? "编辑套件" : "新建套件"))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") {
                    draft.name = trim(draft.name)
                    let part = trim(draft.focus)
                    draft.selectPart(part)
                    draft.scale = trim(draft.scale)
                    if shop.put(draft, notice: existing ? s("已更新套件") : nil) { shop.home() }
                }.disabled(trim(draft.name).isEmpty || trim(draft.focus).isEmpty)
                    .accessibilityIdentifier("kit.save")
            }
        }
        .confirmationDialog(s("连同照片和清单一起删除？"), isPresented: $deleting, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                var value = shop.book
                value.delete(draft.id)
                if shop.commit(value, notice: s("已删除套件")) {
                    if !shop.testing {
                        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [draft.id.uuidString])
                    }
                    shop.home()
                }
            }
        }
    }
}

struct Stats: View {
    @EnvironmentObject private var shop: Store
    var body: some View {
        let kits = shop.book.kits
        let count = kits.reduce(0) { $0 + $1.entries.count }
        let total = kits.reduce(0) { $0 + $1.totalMinutes }
        return PageBody {
            VStack(alignment: .leading, spacing: 14) {
                Text("累计工时").font(.headline)
                Text(minutesText(total)).font(.largeTitle.bold().monospacedDigit()).foregroundStyle(Color.marine)
                Text(countText(count)).font(.headline)
                Divider()
                ForEach(Stage.allCases, id: \.self) { stage in
                    let n = kits.filter { $0.stage == stage }.count
                    HStack {
                        Text(stage.title)
                        ProgressView(value: Double(n), total: Double(max(1, kits.count)))
                        Text("\(n)").monospacedDigit().frame(minWidth: 30)
                    }
                }
            }.panel().accessibilityIdentifier("stats.total")
            ForEach(kits) { kit in
                VStack(alignment: .leading, spacing: 8) {
                    Text(kit.name).font(.headline)
                    Text(countText(kit.entries.count) + "  ·  " + minutesText(kit.totalMinutes))
                        .font(.subheadline).foregroundStyle(Color.muted)
                    Text(s("清单") + "  \(kit.doneCount)/\(kit.steps.count)").font(.subheadline)
                }.panel()
            }
        }.navTitle(s("统计"))
    }
}
