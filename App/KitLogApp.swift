import SwiftUI
import PhotosUI
import KitCore

enum Page: Hashable {
    case shelf, create, rename, journal, editor(UUID?), compare, checklist, export, archive, stats, reminder
}

@main
@MainActor
struct KitLogApp: App {
    @StateObject private var shop = Store()
    var body: some Scene {
        WindowGroup {
            Root().environmentObject(shop).tint(Color.marine)
        }
    }
}

struct Root: View {
    @EnvironmentObject private var shop: Store

    var body: some View {
        NavigationStack(path: $shop.path) {
            Group {
                if let kit = shop.kit {
                    Bench(kit: kit).id(kit.id)
                } else {
                    PageBody {
                        Notice()
                        if shop.locked {
                            Prompt(icon: "lock", title: "资料已保护", detail: "本机记录无法读取，已停止写入。可重试或从备份恢复。")
                            Button("重试") { shop.load() }.buttonStyle(ActionStyle())
                        } else {
                            Prompt(icon: "shippingbox", title: "从第一套开始", detail: "例如，先给船壳拍张试合照，下次选同一部位就能看到变化。")
                            NavigationLink(value: Page.create) { Label("新建套件", systemImage: "plus") }
                                .buttonStyle(ActionStyle())
                            Button("装入拖船示例") { shop.put(Demo.kit()) }.buttonStyle(ActionStyle(primary: false))
                        }
                    }
                }
            }
            .navTitle(s("模型进度本"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink(value: Page.shelf) { Label("套件架", systemImage: "square.grid.2x2") }
                        .accessibilityIdentifier("root.shelf").disabled(shop.locked)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    NavigationLink(value: Page.stats) { Label("统计", systemImage: "chart.bar") }
                        .accessibilityIdentifier("root.stats")
                    NavigationLink(value: Page.archive) { Label("备份与恢复", systemImage: "externaldrive") }
                        .accessibilityIdentifier("root.backup")
                }
            }
            .navigationDestination(for: Page.self) { page in destination(page) }
        }
        .overlay {
            if shop.busy {
                ZStack {
                    Color.black.opacity(0.15).ignoresSafeArea()
                    ProgressView().padding(25).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
            }
        }
        .alert(s("未能完成"), isPresented: Binding(get: { shop.error != nil }, set: { if !$0 { shop.error = nil } })) {
            Button("好") { shop.error = nil }
        } message: { Text(shop.error ?? "") }
    }

    @ViewBuilder private func destination(_ page: Page) -> some View {
        switch page {
        case .shelf: Shelf()
        case .create: KitForm(kit: nil)
        case .archive: BackupView()
        case .stats: Stats()
        default:
            if let kit = shop.kit {
                switch page {
                case .rename: KitForm(kit: kit)
                case .journal: Journal(kit: kit)
                case .editor(let id): Editor(kit: kit, entry: kit.entries.first { $0.id == id })
                case .compare: Comparison(kit: kit)
                case .checklist: Checklist(kit: kit)
                case .export: ExportView(kit: kit)
                case .reminder: ReminderView(kit: kit)
                default: EmptyView()
                }
            }
        }
    }
}

struct Notice: View {
    @EnvironmentObject private var shop: Store
    var body: some View {
        if let message = shop.message {
            HStack(spacing: 12) {
                if let id = shop.recentPhoto {
                    NavigationLink(value: Page.editor(id)) {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                            Text(message).font(.subheadline.bold())
                            Image(systemName: "pencil")
                        }.frame(minHeight: 44)
                    }
                    .accessibilityLabel(message + " · " + s("修改记录"))
                    .accessibilityIdentifier("log.details")
                } else {
                    Label(message, systemImage: "checkmark.circle.fill").font(.subheadline.bold())
                }
                Spacer()
                if shop.previous != nil {
                    Button("撤回") { shop.undo() }.frame(minWidth: 44, minHeight: 44).accessibilityIdentifier("log.undo")
                }
                Button { shop.clearNotice() } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }.accessibilityLabel("关闭")
            }.foregroundStyle(Color.marine)
        }
    }
}

struct Bench: View {
    @EnvironmentObject private var shop: Store
    let kit: Kit
    @State private var picker: PhotosPickerItem?
    @State private var camera = false
    @State private var partName = ""
    @State private var addPart = false
    @State private var fixturePicker = false
    private var frames: [Entry] { kit.photos(kit.focus) }
    private var pair: Pair? { kit.pair(kit.focus) }

    var body: some View {
        PageBody {
            header
            compareCard
            planCard
            HStack(spacing: 12) {
                NavigationLink(value: Page.checklist) {
                    Label(s("清单") + "  \(kit.doneCount)/\(kit.steps.count)", systemImage: "checklist")
                }.accessibilityIdentifier("bench.checklist")
                Spacer()
                NavigationLink(value: Page.journal) { Label("时间线", systemImage: "list.bullet") }
                    .accessibilityIdentifier("bench.journal")
            }.font(.headline).frame(minHeight: 44)
            if kit.entries.isEmpty {
                Prompt(icon: "camera.viewfinder", title: "还没有照片", detail: "例如，先给船壳拍张试合照，下次选同一部位就能看到变化。")
            } else {
                ForEach(kit.entries.reversed()) { entry in
                    NavigationLink(value: Page.editor(entry.id)) { LogRow(entry: entry) }
                        .buttonStyle(.plain).accessibilityIdentifier("bench.entry")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                Notice()
                HStack(spacing: 10) {
                    Button { camera = true } label: {
                        Image(systemName: "camera").font(.title3.weight(.medium)).frame(width: 52, height: 52)
                            .background(Color.sheetPaper, in: RoundedRectangle(cornerRadius: 15))
                    }.accessibilityLabel("叠影拍摄")
                    if shop.testing {
                        Button { fixturePicker = true } label: { Label("选图即记", systemImage: "photo.badge.plus") }
                            .buttonStyle(ActionStyle()).accessibilityIdentifier("bench.quick")
                    } else {
                        PhotosPicker(selection: $picker, matching: .images) {
                            Label("选图即记", systemImage: "photo.badge.plus")
                        }.buttonStyle(ActionStyle()).accessibilityIdentifier("bench.photo")
                    }
                    NavigationLink(value: Page.editor(nil)) {
                        Image(systemName: "square.and.pencil").font(.title3.weight(.medium)).frame(width: 52, height: 52)
                            .background(Color.sheetPaper, in: RoundedRectangle(cornerRadius: 15))
                    }.accessibilityLabel("写记录").accessibilityIdentifier("bench.editor")
                }
            }.dock()
        }
        .onChange(of: picker) { _, item in
            guard let item else { return }
            let id = kit.id, part = kit.focus
            shop.busy = true
            Task { @MainActor in
                defer { shop.busy = false; picker = nil }
                do {
                    let raw = try await item.loadTransferable(type: Data.self)
                    shop.importPhoto(raw, to: id, part: part)
                } catch { shop.error = s("无法读取照片，请改选本机图片。") }
            }
        }
        .sheet(isPresented: $fixturePicker) {
            if shop.testing {
                let sample = Demo.drawing(5)
                Button {
                    fixturePicker = false
                    shop.importPhoto(sample, to: kit.id, part: kit.focus)
                } label: {
                    FrameImage(data: sample, height: 210)
                }.accessibilityLabel("添加照片").accessibilityIdentifier("fixture.photo")
                    .padding().presentationDetents([.medium])
            }
        }
        .fullScreenCover(isPresented: $camera) {
            CameraPage(guide: frames.last?.photo) { data in
                camera = false
                if let data { shop.savePhoto(data, to: kit.id, part: kit.focus) }
            }
        }
        .alert(s("新部位"), isPresented: $addPart) {
            TextField(s("例如，船尾"), text: $partName)
            Button("取消", role: .cancel) {}
            Button("使用") {
                let part = trim(partName)
                if !part.isEmpty { shop.update { $0.selectPart(part) } }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if kit.isExample {
                    Text("示例").font(.caption.bold()).foregroundStyle(Color.brass)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Color.brass.opacity(0.10), in: Capsule())
                }
                Text(kit.stage.title + (kit.scale.isEmpty ? "" : "  /  " + kit.scale))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.marine)
                Spacer()
                Text(countText(kit.entries.count)).font(.subheadline.monospacedDigit())
                    .foregroundStyle(Color.muted).accessibilityIdentifier("bench.count")
            }
            NavigationLink(value: Page.rename) {
                HStack {
                    Text(kit.name).font(.title.bold()).foregroundStyle(Color.graphite).multilineTextAlignment(.leading)
                    Image(systemName: "pencil").font(.callout)
                }.frame(minHeight: 44)
            }.accessibilityIdentifier("bench.kit")
        }
    }

    private var compareCard: some View {
        VStack(spacing: 11) {
            HStack {
                Menu {
                    ForEach(kit.parts, id: \.self) { part in
                        Button { shop.update { $0.focus = part } } label: {
                            if kit.focus == part { Label(part, systemImage: "checkmark") } else { Text(part) }
                        }
                    }
                    Button { partName = ""; addPart = true } label: { Label("新部位", systemImage: "plus") }
                    if kit.parts.count > 1 && !kit.entries.contains(where: { $0.part == kit.focus }) {
                        Button(role: .destructive) {
                            shop.update { $0.removeEmptyPart(kit.focus) }
                        } label: { Label(s("移除") + " · " + kit.focus, systemImage: "minus.circle") }
                    }
                } label: {
                    HStack { Text(kit.focus).font(.headline); Image(systemName: "chevron.down").font(.caption) }
                        .frame(minHeight: 44)
                }
                Spacer()
                if let change = pair?.change {
                    Text(deltaText(change)).font(.headline.monospacedDigit()).foregroundStyle(Color.brass)
                }
                NavigationLink(value: Page.export) {
                    Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44)
                }.accessibilityLabel("出图").accessibilityIdentifier("bench.export")
            }
            NavigationLink(value: Page.compare) {
                PairStrip(first: pair?.before ?? frames.first, last: pair?.after)
            }.buttonStyle(.plain).accessibilityLabel(s("部位对比") + " " + kit.focus)
                .accessibilityValue(String(format: s("%d 张照片"), frames.count))
                .accessibilityIdentifier("bench.compare")
        }.panel(14)
    }

    private var planCard: some View {
        HStack {
            NavigationLink(value: Page.editor(kit.entries.last?.id)) {
                VStack(alignment: .leading, spacing: 5) {
                    Label("下一步", systemImage: "arrow.turn.down.right").font(.subheadline.bold()).foregroundStyle(Color.marine)
                    Text(kit.plan.isEmpty ? s("写下下次要做的事") : kit.plan)
                        .font(.headline).foregroundStyle(Color.graphite).multilineTextAlignment(.leading)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.accessibilityLabel(s("下一步") + " " + (kit.plan.isEmpty ? s("写下下次要做的事") : kit.plan))
                .accessibilityIdentifier("bench.plan")
            NavigationLink(value: Page.reminder) {
                Image(systemName: "bell").frame(width: 44, height: 44)
            }.accessibilityLabel("提醒").accessibilityIdentifier("bench.reminder")
        }.panel(14)
    }
}
