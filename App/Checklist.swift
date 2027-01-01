import SwiftUI
import KitCore

enum Techniques {
    static let examples: [String: String] = [
        "清点零件": "按板件编号清点，把缺件位置拍下来。",
        "清洗板件": "记下洗净和晾干的板件编号。",
        "剪下零件": "留下少量水口，按装配顺序分组。",
        "修整水口": "拍一张侧光照，检查残留的凸点。",
        "试合": "不上胶拼一次，圈出需要调整的缝隙。",
        "标记左右件": "在看不见的内侧标记左右，合照留底。",
        "去除合模线": "沿曲面检查分模痕，保留应有的棱角。",
        "接缝处理": "从同一角度记录合缝前后的轮廓。",
        "补土填缝": "记录凹陷位置，干透后复查收缩。",
        "湿磨": "记下砂纸目数和停在哪一遍。",
        "检查对称": "正对中线取景，核对两侧高度。",
        "复刻刻线": "用近照对照原线端点，避免延伸过头。",
        "打定位孔": "先标孔心，记下孔径和中心距。",
        "加装铜针": "量好露出长度，试装时检查偏斜。",
        "延长部件": "用同一对端点测量改造前后的长度。",
        "削薄边缘": "用侧面照片比较边缘厚度。",
        "增加铆钉": "标出首尾两点，记下间距和数量。",
        "加装护栏": "从甲板高度检查立柱是否齐平。",
        "遮盖": "记录胶带边缘位置，拆下后检查渗色。",
        "喷底漆": "用斜光检查底漆暴露的小坑和接缝。",
        "调配主色": "在试色片旁记下各色份数和稀释比。",
        "分层喷涂": "每层干后拍一张，比较遮盖程度。",
        "划水线": "以底座为基准，量两端水线高度。",
        "细节笔涂": "记下笔尖规格和还没补完的小件。",
        "渗线": "先拍浅槽局部，擦拭后复查线宽。",
        "干扫": "记录高光颜色，比较凸起处的明暗。",
        "贴水贴": "拍下编号和方向，干后检查气泡。",
        "旧化掉漆": "先选经常接触的边角，逐次比较磨损范围。",
        "添加积尘": "对照底部和上表面的积尘深浅。",
        "消光保护": "在相同灯位下比较表面反光。",
        "安装透明件": "斜看边缘，检查雾化和胶痕。",
        "安装缆桩": "俯拍船尾，核对左右缆桩间距。",
        "检查可动范围": "记录两个极限位置，标出干涉点。",
        "制作底座": "记录支撑位置与水平放置时的姿态。",
        "补色检查": "换到自然光下，列出漏涂的小面。",
        "成品拍照": "重现开工时的角度，补齐最终对照图。",
    ]

    static let sections: [(String, [String])] = [
        ("准备", ["清点零件", "清洗板件", "剪下零件", "修整水口", "试合", "标记左右件"]),
        ("修整", ["去除合模线", "接缝处理", "补土填缝", "湿磨", "检查对称", "复刻刻线"]),
        ("改造", ["打定位孔", "加装铜针", "延长部件", "削薄边缘", "增加铆钉", "加装护栏"]),
        ("上色", ["遮盖", "喷底漆", "调配主色", "分层喷涂", "划水线", "细节笔涂"]),
        ("质感", ["渗线", "干扫", "贴水贴", "旧化掉漆", "添加积尘", "消光保护"]),
        ("收尾", ["安装透明件", "安装缆桩", "检查可动范围", "制作底座", "补色检查", "成品拍照"])
    ]
}

struct Checklist: View {
    @EnvironmentObject private var shop: Store
    let kit: Kit
    @State private var title = ""
    @State private var browsing = false
    @State private var removing: Step?
    private var names: Set<String> { Set(kit.steps.map(\.title)) }

    var body: some View {
        PageBody {
            VStack(alignment: .leading, spacing: 12) {
                Heading("已做清单", "\(kit.doneCount) / \(kit.steps.count)")
                ProgressView(value: Double(kit.doneCount), total: Double(max(1, kit.steps.count)))
                HStack {
                    TextField("自建步骤", text: $title).field().accessibilityIdentifier("steps.title")
                    Button { add(trim(title)); title = "" } label: {
                        Image(systemName: "plus.circle.fill").font(.title2).frame(width: 44, height: 44)
                    }.disabled(trim(title).isEmpty || names.contains(trim(title))).accessibilityLabel("添加")
                        .accessibilityIdentifier("steps.add")
                }
            }.panel()
            if kit.steps.isEmpty {
                Prompt(icon: "checklist", title: "列出要做的事", detail: "试试从手法库加入试合、湿磨和喷底漆。")
            }
            group(done: false)
            group(done: true)
        }
        .navTitle(s("清单"))
        .safeAreaInset(edge: .bottom) {
            Button { browsing = true } label: {
                Label("手法库", systemImage: "square.stack.3d.up")
            }.buttonStyle(ActionStyle()).accessibilityIdentifier("steps.library").dock()
        }
        .sheet(isPresented: $browsing) {
            NavigationStack {
                TechniqueShelf()
                    .toolbar { ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { browsing = false }.accessibilityIdentifier("tech.done")
                    } }
            }
        }
        .confirmationDialog(s("移除这个步骤？"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { step in
            Button("移除", role: .destructive) { shop.update { kit in kit.steps.removeAll { $0.id == step.id } } }
        }
    }

    @ViewBuilder private func group(done: Bool) -> some View {
        let items = kit.steps.filter { $0.done == done }
        if !items.isEmpty {
            Heading(done ? "已做" : "待做", "\(items.count)")
            VStack(spacing: 0) {
                ForEach(items) { step in
                    HStack {
                        Button {
                            shop.update { value in
                                if let i = value.steps.firstIndex(where: { $0.id == step.id }) { value.steps[i].done.toggle() }
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(Color.marine)
                                Text(step.title).foregroundStyle(done ? Color.muted : Color.graphite).strikethrough(done)
                                Spacer()
                            }.frame(minHeight: 52).contentShape(Rectangle())
                        }.accessibilityLabel(step.title)
                            .accessibilityIdentifier(done ? "steps.checked" : "steps.pending")
                            .accessibilityValue(s(done ? "已做" : "待做"))
                        Button { removing = step } label: {
                            Image(systemName: "minus.circle").frame(width: 44, height: 44).foregroundStyle(Color.muted)
                        }.accessibilityLabel("移除")
                    }
                    if step.id != items.last?.id { Divider() }
                }
            }.panel(12)
        }
    }

    private func add(_ name: String) {
        guard !name.isEmpty && !names.contains(name) else { return }
        shop.update { $0.steps.append(Step(name)) }
    }
}

struct TechniqueShelf: View {
    @EnvironmentObject private var shop: Store
    private var names: Set<String> { Set(shop.kit?.steps.map(\.title) ?? []) }

    var body: some View {
        PageBody {
            ForEach(Techniques.sections.indices, id: \.self) { i in
                let section = Techniques.sections[i]
                Heading(section.0)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 275), spacing: 12)], spacing: 12) {
                    ForEach(section.1, id: \.self) { key in
                        let name = s(key)
                        let exists = names.contains(name)
                        Button {
                            if !exists { shop.update { $0.steps.append(Step(name)) } }
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(name).font(.headline).foregroundStyle(Color.graphite)
                                    if let example = Techniques.examples[key] {
                                        Text(s(example)).font(.subheadline).foregroundStyle(Color.muted)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }.multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                Image(systemName: exists ? "checkmark.circle.fill" : "plus.circle")
                                    .font(.title3).foregroundStyle(Color.marine)
                            }.panel(14)
                        }.disabled(exists).accessibilityIdentifier("tech.item")
                    }
                }
            }
        }.navTitle(s("手法库"))
    }
}
