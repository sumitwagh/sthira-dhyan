import SwiftUI

struct OnboardingView: View {
    @Environment(Store.self) private var store
    @State private var step = 0
    @State private var time = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: Date()) ?? Date()
    private let steps = ["welcome", "exp", "goals", "time", "tech", "tod", "safety", "ready"]

    var body: some View {
        @Bindable var store = store
        VStack(spacing: 20) {
            HStack(spacing: 4) {
                ForEach(0..<steps.count, id: \.self) { i in
                    Capsule().fill(i <= step ? Color.sage : Color.line).frame(height: 4)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) { page }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
            }
            HStack {
                if step > 0 { Button(T("back")) { withAnimation { step -= 1 } }.buttonStyle(SecondaryButton()) }
                Spacer()
                Button(nextLabel) { next() }.buttonStyle(PrimaryButton())
                    .disabled(steps[step] == "goals" && store.state.goals.isEmpty)
            }
        }
        .padding(20)
        .background(Color.bg.ignoresSafeArea())
    }

    private var nextLabel: String {
        switch steps[step] { case "safety": return T("ob_safety_ack"); case "ready": return T("start"); default: return T("next") }
    }

    @ViewBuilder private var page: some View {
        @Bindable var store = store
        switch steps[step] {
        case "welcome":
            LanguagePicker()
            Orb().frame(width: 160, height: 160).frame(maxWidth: .infinity)
            Text(T("ob_welcome_title")).font(.display(30))
            Text(T("ob_welcome_body")).foregroundStyle(Color.muted)
            Text(T("ob_name")).font(.ui(15)).foregroundStyle(Color.muted)
            TextField(T("ob_name_ph"), text: $store.state.name)
                .textFieldStyle(.plain).padding(12)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.line))
            DisclosureGroup(T("ac_ob")) { AccountView(compact: true).padding(.top, 10) }
                .font(.ui(15, .medium)).tint(Color.sageDeep)
                .padding(14).background(Color.surface, in: RoundedRectangle(cornerRadius: 14))
        case "exp":
            Text(T("ob_exp_title")).font(.display(28))
            ForEach(["never", "some", "regular"], id: \.self) { e in
                optionCard(T("exp_\(e)"), T("exp_\(e)_d"), selected: store.state.exp == e) { store.state.exp = e }
            }
        case "goals":
            Text(T("ob_goals_title")).font(.display(28))
            Text(T("ob_goals_sub")).foregroundStyle(Color.muted)
            Flow {
                ForEach(["relax", "focus", "emotion", "aware", "sleep", "spirit", "wisdom"], id: \.self) { g in
                    Pill(text: T("goal_\(g)"), selected: store.state.goals.contains(g)) {
                        if let i = store.state.goals.firstIndex(of: g) { store.state.goals.remove(at: i) } else { store.state.goals.append(g) }
                    }
                }
            }
        case "time":
            Text(T("ob_time_title")).font(.display(28))
            Text(T("ob_time_sub")).foregroundStyle(Color.muted)
            Flow {
                ForEach(Store.durations, id: \.self) { m in
                    Pill(text: T("min_short", ["n": m]), selected: store.state.avail == m) { store.state.avail = m }
                }
            }
        case "tech":
            Text(T("ob_tech_title")).font(.display(28))
            ForEach(["breath", "body", "guided", "unsure"], id: \.self) { e in
                optionCard(T("tech_\(e)"), nil, selected: store.state.tech == e) { store.state.tech = e }
            }
        case "tod":
            Text(T("ob_tod_title")).font(.display(28))
            Flow {
                ForEach(["morning", "afternoon", "evening"], id: \.self) { e in
                    Pill(text: T("tod_\(e)"), selected: store.state.tod == e) {
                        store.state.tod = e
                        let h = ["morning": (7, 0), "afternoon": (13, 30), "evening": (19, 0)][e]!
                        time = Calendar.current.date(bySettingHour: h.0, minute: h.1, second: 0, of: Date()) ?? time
                    }
                }
            }
            DatePicker(T("s_reminder_time"), selection: $time, displayedComponents: .hourAndMinute)
                .font(.ui(16))
        case "safety":
            Text(T("ob_safety_title")).font(.display(28))
            ForEach(1...3, id: \.self) { i in
                Label { Text(T("ob_safety_\(i)")) } icon: { Image(systemName: "leaf").foregroundStyle(Color.sage) }
            }
        default:
            Orb().frame(width: 160, height: 160).frame(maxWidth: .infinity)
            Text(T("ob_ready_title")).font(.display(30))
            Text(T("ob_ready_body", ["min": store.state.planMin])).foregroundStyle(Color.muted)
        }
    }

    private func optionCard(_ title: String, _ sub: String?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ui(17, .semibold)).foregroundStyle(Color.ink)
                if let sub { Text(sub).font(.ui(14)).foregroundStyle(Color.muted) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(14)
            .background(selected ? Color.sageSoft : Color.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(selected ? Color.sage : Color.line, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
    }

    private func next() {
        let s = steps[step]
        if s == "tod" {
            let c = Calendar.current.dateComponents([.hour, .minute], from: time)
            store.state.reminderTime = String(format: "%02d:%02d", c.hour ?? 7, c.minute ?? 0)
        }
        if s == "safety" { store.planInit() }
        if step < steps.count - 1 { withAnimation { step += 1 }; return }
        store.state.onboarded = true
        if store.state.createdAt == nil { store.state.createdAt = Date() }
        Task {
            if await Reminders.requestPermission() {
                Reminders.schedule(on: store.state.reminderOn, time: store.state.reminderTime)
            }
        }
    }
}
