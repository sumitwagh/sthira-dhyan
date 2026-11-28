import SwiftUI

struct JournalView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var composing = false
    @State private var confirmDelete: JournalEntry?

    var body: some View {
        let entries = store.state.journal.sorted { $0.at > $1.at }
        List {
            Section {
                Text(T("journal_sub")).font(.ui(14)).foregroundStyle(Color.muted).listRowBackground(Color.clear)
            }
            if entries.isEmpty {
                Text(T("j_empty")).foregroundStyle(Color.muted).listRowBackground(Color.clear)
            }
            ForEach(entries) { e in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(e.at.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Locale(identifier: "mr_IN"))) + (e.min.map { " · " + T("j_session", ["n": Int($0)]) } ?? ""))
                            .font(.ui(12)).foregroundStyle(Color.muted)
                        Spacer()
                        if let m = e.mood { Chip(text: T("mood_\(m)"), tint: .kesar, bg: .kesarSoft) }
                    }
                    if !e.text.isEmpty { Text(e.text).font(.ui(16)) }
                }
                .padding(.vertical, 4)
                .listRowBackground(Color.surface)
                .swipeActions { Button(T("delete"), role: .destructive) { confirmDelete = e } }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.bg.ignoresSafeArea())
        .navigationTitle(T("journal_title"))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { Button(T("close")) { dismiss() } }
            ToolbarItem(placement: .topBarTrailing) { Button { composing = true } label: { Image(systemName: "square.and.pencil") }.accessibilityLabel(T("j_new")) }
        }
        .sheet(isPresented: $composing) { NavigationStack { JournalComposer(prefill: "") } }
        .confirmationDialog(T("confirm_delete"), isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }), titleVisibility: .visible) {
            Button(T("yes_delete"), role: .destructive) {
                if let d = confirmDelete { store.state.journal.removeAll { $0.id == d.id } }
                confirmDelete = nil
            }
            Button(T("cancel"), role: .cancel) { confirmDelete = nil }
        }
    }
}

struct JournalComposer: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let prefill: String
    @State private var text = ""
    @State private var mood: Int?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Eyebrow(text: T("j_mood"))
                Flow { ForEach(1...5, id: \.self) { m in Pill(text: T("mood_\(m)"), selected: mood == m) { mood = mood == m ? nil : m } } }
                TextField(T("j_ph"), text: $text, axis: .vertical)
                    .lineLimit(6...14).padding(12)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.line))
            }
            .padding(20)
        }
        .screen()
        .navigationTitle(T("j_new"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { Button(T("cancel")) { dismiss() } }
            ToolbarItem(placement: .topBarTrailing) {
                Button(T("save")) {
                    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !t.isEmpty || mood != nil else { dismiss(); return }
                    store.state.journal.append(JournalEntry(at: Date(), mood: mood, text: t))
                    store.checkBadges(); store.flash(T("saved_toast"))
                    dismiss()
                }
            }
        }
        .onAppear { if text.isEmpty { text = prefill } }
    }
}
