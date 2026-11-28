import SwiftUI

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false

    private var reminderDate: Binding<Date> {
        Binding(
            get: {
                let p = store.state.reminderTime.split(separator: ":").compactMap { Int($0) }
                return Calendar.current.date(bySettingHour: p.first ?? 7, minute: p.count > 1 ? p[1] : 0, second: 0, of: Date()) ?? Date()
            },
            set: {
                let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                store.state.reminderTime = String(format: "%02d:%02d", c.hour ?? 7, c.minute ?? 0)
                Reminders.schedule(on: store.state.reminderOn, time: store.state.reminderTime)
            }
        )
    }

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                LanguagePicker().padding(.vertical, 6)
            } header: { Text(T("s_lang") + " · " + (AppLang.isEN ? "भाषा" : "Language")) } footer: { Text(T("s_lang_note")) }
            Section(T("ac_title")) { AccountView().padding(.vertical, 6) }
            Section(T("ob_name")) {
                TextField(T("ob_name_ph"), text: $store.state.name)
            }
            Section {
                Picker(T("s_voice"), selection: $store.state.voiceName) {
                    Text(T("v_female")).tag("female")
                    Text(T("v_male")).tag("male")
                }
                Toggle(T("s_haptics"), isOn: $store.state.haptics)
            } header: { Text(T("s_voice")) } footer: { Text(T("s_voice_sub")) }

            Section(T("snd_title")) { SoundPicker().padding(.vertical, 6) }

            Section {
                Toggle(T("s_reminder_on"), isOn: Binding(get: { store.state.reminderOn }, set: { on in
                    store.state.reminderOn = on
                    Task { if on { _ = await Reminders.requestPermission() }; Reminders.schedule(on: on, time: store.state.reminderTime) }
                }))
                DatePicker(T("s_reminder_time"), selection: reminderDate, displayedComponents: .hourAndMinute)
                Stepper(T("s_weekly_v", ["n": store.state.weekly]), value: $store.state.weekly, in: 1...7)
            } header: { Text(T("s_reminder")) } footer: { Text(T("s_reminder_note_ios")) }

            Section(T("s_daily")) {
                Picker(T("s_daily"), selection: $store.state.avail) { ForEach(Store.durations, id: \.self) { Text(T("min_short", ["n": $0])).tag($0) } }
                Picker(T("s_plan"), selection: $store.state.planMin) { ForEach(Store.durations, id: \.self) { Text(T("min_short", ["n": $0])).tag($0) } }
            }

            Section(T("s_goals")) {
                Flow {
                    ForEach(["relax", "focus", "emotion", "aware", "sleep", "spirit", "wisdom"], id: \.self) { g in
                        Pill(text: T("goal_\(g)"), selected: store.state.goals.contains(g)) {
                            if let i = store.state.goals.firstIndex(of: g) { store.state.goals.remove(at: i) } else { store.state.goals.append(g) }
                        }
                    }
                }.padding(.vertical, 6)
            }

            Section(T("s_safety")) {
                ForEach(TA("safety_full"), id: \.self) { Text($0).font(.ui(15)) }
            }

            Section {
                Text(store.cloud.signedIn ? T("ac_device_cloud") : T("s_device_note")).font(.ui(14)).foregroundStyle(Color.muted)
                Button(T("s_reset"), role: .destructive) { confirmReset = true }
            } header: { Text(T("s_account")) }

            Section(T("about_title")) {
                Text(T("about_voice")).font(.ui(13)).foregroundStyle(Color.muted)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.bg.ignoresSafeArea())
        .navigationTitle(T("settings_title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(T("done")) { dismiss() } } }
        .confirmationDialog(T("s_reset_q"), isPresented: $confirmReset, titleVisibility: .visible) {
            Button(T("s_reset_yes"), role: .destructive) { store.resetAll(); Reminders.schedule(on: false, time: ""); dismiss() }
            Button(T("cancel"), role: .cancel) {}
        }
    }
}

/// मराठी / English switch. Changes the whole app (content, guidance voice, dates and numbers).
struct LanguagePicker: View {
    @Environment(Store.self) private var store
    var body: some View {
        HStack(spacing: 8) {
            ForEach(["mr", "en"], id: \.self) { l in
                Pill(text: l == "en" ? "English" : "मराठी", selected: store.state.lang == l) { set(l) }
                    .environment(\.locale, Locale(identifier: l == "en" ? "en_IN" : "mr_IN"))
            }
        }
        .accessibilityLabel("Language / भाषा")
    }

    private func set(_ l: String) {
        guard store.state.lang != l else { return }
        AudioEngine.shared.stopVoice()
        store.state.lang = l
        if store.state.onboarded { Reminders.schedule(on: store.state.reminderOn, time: store.state.reminderTime) }
    }
}
