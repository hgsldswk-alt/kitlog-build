import SwiftUI
import KitCore

struct Comparison: View {
    @EnvironmentObject private var shop: Store
    let kit: Kit
    @State private var opacity = 0.5
    private var frames: [Entry] { kit.photos(kit.focus) }
    var body: some View {
        PageBody {
            HStack {
                Menu {
                    ForEach(kit.parts, id: \.self) { part in
                        Button(part) { shop.update { $0.focus = part } }
                    }
                } label: {
                    Label(kit.focus, systemImage: "chevron.up.chevron.down").font(.headline).frame(minHeight: 44)
                }.accessibilityIdentifier("compare.part")
                Spacer()
                Text(String(format: s("%d 张照片"), frames.count)).font(.subheadline).foregroundStyle(Color.muted)
            }
            if let pair = kit.pair(kit.focus) {
                VStack(alignment: .leading, spacing: 12) {
                    PairStrip(first: pair.before, last: pair.after)
                    if let change = pair.change {
                        Divider()
                        HStack {
                            Label("尺寸变化", systemImage: "ruler")
                            Spacer()
                            Text(deltaText(change)).font(.title3.bold().monospacedDigit()).foregroundStyle(Color.brass)
                                .accessibilityIdentifier("compare.delta")
                        }
                    }
                }.panel()
                overlay(pair)
                baseline
            } else {
                Prompt(icon: "rectangle.on.rectangle", title: "还差对照照片", detail: "两次都选同一部位，例如船壳打磨前后。")
                Button("回到工作台补拍") { shop.home() }.buttonStyle(ActionStyle())
            }
            if !kit.missing.isEmpty {
                Heading("待补拍", "\(kit.missing.count)")
                ForEach(kit.missing, id: \.self) { part in
                    Button {
                        if shop.update(nil, { $0.focus = part }) { shop.home() }
                    } label: {
                        HStack {
                            Label(part, systemImage: "camera.viewfinder")
                            Spacer()
                            Text("\(kit.photos(part).count)/2").monospacedDigit()
                            Image(systemName: "chevron.right")
                        }.panel()
                    }
                }
            }
        }
        .navTitle(s("部位对比"))
        .safeAreaInset(edge: .bottom) {
            NavigationLink(value: Page.export) { Label("出图", systemImage: "square.and.arrow.up") }
                .buttonStyle(ActionStyle()).accessibilityIdentifier("compare.export").dock()
        }
    }

    private func overlay(_ pair: Pair) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading("叠影检查")
            ZStack {
                FrameImage(data: pair.before.photo, height: 210)
                FrameImage(data: pair.after.photo, height: 210).opacity(opacity)
            }
            Slider(value: $opacity, in: 0...1) {
                Text("改后照片透明度")
            } minimumValueLabel: {
                Text("改前")
            } maximumValueLabel: {
                Text("改后")
            }.font(.caption).accessibilityIdentifier("compare.slider")
        }.panel()
    }

    private var baseline: some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading("锁定基准")
            Text("锁定一张旧照，补记更早的照片也不会改变对比起点。")
                .font(.subheadline).foregroundStyle(Color.muted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(frames.dropLast()) { entry in
                        Button {
                            shop.update { _ = $0.pin(entry.id, for: kit.focus) }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                FrameImage(data: entry.photo, height: 80).frame(width: 116)
                                Label(shortDay(entry.date), systemImage: kit.pins[kit.focus] == entry.id ? "pin.fill" : "pin")
                                    .font(.caption)
                            }
                        }
                    }
                }
            }
            if kit.pins[kit.focus] != nil {
                Button("恢复最早照片") { shop.update { _ = $0.pin(nil, for: kit.focus) } }.frame(minHeight: 44)
            }
        }.panel()
    }
}
