import SwiftUI
import UserNotifications
import KitCore

struct ReminderView: View {
    @EnvironmentObject private var shop: Store
    let kit: Kit
    @State private var time = Date().addingTimeInterval(86400)
    @State private var pending: Date?
    @State private var saving = false
    @State private var feedback = ""
    private var key: String { kit.id.uuidString }

    var body: some View {
        PageBody {
            VStack(alignment: .leading, spacing: 14) {
                Heading("下一步")
                Text(kit.plan.isEmpty ? kit.name : kit.plan).font(.title3.weight(.medium))
                DatePicker(s("提醒时间"), selection: $time, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.compact)
                Text("仅在本机提醒一次。修改计划后，请重新设置提醒。").font(.subheadline).foregroundStyle(Color.muted)
            }.panel().accessibilityIdentifier("reminder.panel")
            if let pending {
                Text(pending.formatted(date: .abbreviated, time: .shortened)).font(.headline)
                Button("取消提醒", role: .destructive) {
                    if !shop.testing {
                        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [key])
                    }
                    self.pending = nil
                    feedback = s("提醒已取消")
                }.frame(minHeight: 44)
            }
            if !feedback.isEmpty { Text(feedback).foregroundStyle(Color.marine) }
        }
        .navTitle(s("提醒"))
        .safeAreaInset(edge: .bottom) {
            Button { Task { await schedule() } } label: {
                Label("设置提醒", systemImage: "bell")
            }.buttonStyle(ActionStyle()).disabled(saving || shop.testing).accessibilityIdentifier("reminder.save").dock()
        }
        .task {
            guard !shop.testing else { return }
            let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
            if let trigger = requests.first(where: { $0.identifier == key })?.trigger as? UNCalendarNotificationTrigger,
               let fire = trigger.nextTriggerDate() {
                pending = fire
                time = fire
            }
        }
    }

    @MainActor private func schedule() async {
        guard !shop.testing else { return }
        saving = true
        defer { saving = false }
        let center = UNUserNotificationCenter.current()
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                feedback = s("通知权限未开启，请在系统设置中允许通知。")
                return
            }
            let content = UNMutableNotificationContent()
            content.title = kit.name
            content.body = kit.plan.isEmpty ? s("继续制作") : kit.plan
            content.sound = .default
            let fields = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: time)
            let trigger = UNCalendarNotificationTrigger(dateMatching: fields, repeats: false)
            guard let date = trigger.nextTriggerDate(), date > Date() else {
                feedback = s("请选择未来的时间。")
                return
            }
            try await center.add(UNNotificationRequest(identifier: key, content: content, trigger: trigger))
            pending = date
            feedback = s("提醒已设置")
        } catch { shop.error = error.localizedDescription }
    }
}
