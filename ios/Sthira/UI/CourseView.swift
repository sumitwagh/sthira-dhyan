import SwiftUI

struct CourseView: View {
    @Environment(Store.self) private var store
    @State private var tab = "course"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text(T("learn_sub")).foregroundStyle(Color.muted)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(["course", "tech", "refs", "saved", "done"], id: \.self) { k in
                            Pill(text: T("tab_" + k), selected: tab == k) { tab = k }
                        }
                    }
                }
                switch tab {
                case "tech": techniques
                case "refs": ReferencesView()
                case "saved": savedList
                case "done": doneList
                default: levels
                }
            }
            .padding(20)
        }
        .screen()
        .navigationTitle(T("learn_title"))
        .toolbar { AppToolbar() }
        .navigationDestination(for: Lesson.self) { LessonView(lesson: $0) }
        .navigationDestination(for: WisdomLesson.self) { WisdomLessonView(lesson: $0) }
    }

    private var levels: some View {
        VStack(alignment: .leading, spacing: 30) {
            ForEach(Content.course.levels) { lv in
                let ls = Content.lessons(level: lv.n)
                let d = ls.filter { store.isDone($0) }.count
                let open = store.lessonState(ls[0]) != .locked
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        ZStack { Circle().fill(open ? Color.sage : Color.sunk); Text(D(lv.n)).font(.display(20)).foregroundStyle(open ? Color.onSage : Color.faint) }
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(lv.name).font(.display(22))
                            Text(lv.sub + " · " + T("lessons_count", ["d": d, "t": ls.count])).font(.ui(13)).foregroundStyle(Color.muted)
                        }
                        Spacer()
                        if d == ls.count { Chip(text: T("completed"), tint: .sageDeep, bg: .sageSoft) }
                        else if !open { Image(systemName: "lock.fill").foregroundStyle(Color.faint) }
                    }
                    Text(lv.desc).font(.ui(15))
                    Meter(value: Double(d) / Double(ls.count))
                    VStack(spacing: 0) { ForEach(ls) { LessonRow(lesson: $0) } }
                    let books = Content.course.books.filter { $0.lvl == lv.n }
                    if !books.isEmpty {
                        Text(T("further_reading") + ": " + books.map { "\($0.t) (\($0.a))" }.joined(separator: ", "))
                            .font(.ui(12)).foregroundStyle(Color.muted)
                    }
                }
                .opacity(open ? 1 : 0.7)
            }
        }
    }

    private var techniques: some View {
        VStack(spacing: 12) {
            ForEach(Content.techniques) { x in
                Card {
                    HStack { Text(x.name).font(.display(19)); Spacer(); SaveButton(id: x.id) }
                    Text(x.purpose).font(.ui(15))
                    Flow { Chip(text: x.level, tint: .sageDeep, bg: .sageSoft); ForEach(x.tags, id: \.self) { Chip(text: $0) } }
                }
            }
        }
    }

    private var savedList: some View {
        let ls = Content.course.lessons.filter { store.state.saved.contains($0.id) }
        let ws = Content.wisdom.lessons.filter { store.state.saved.contains($0.id) }
        return VStack(alignment: .leading, spacing: 0) {
            if ls.isEmpty && ws.isEmpty { Text(T("saved_empty")).foregroundStyle(Color.muted) }
            ForEach(ls) { LessonRow(lesson: $0) }
            ForEach(ws) { WisdomRow(lesson: $0) }
        }
    }

    private var doneList: some View {
        let ls = Content.course.lessons.filter { store.isDone($0) }
        return VStack(alignment: .leading, spacing: 0) {
            if ls.isEmpty { Text(T("done_empty")).foregroundStyle(Color.muted) }
            ForEach(ls) { LessonRow(lesson: $0) }
        }
    }
}

struct SaveButton: View {
    @Environment(Store.self) private var store
    let id: String
    var body: some View {
        let on = store.state.saved.contains(id)
        Button { store.toggleSaved(id) } label: {
            Image(systemName: on ? "bookmark.fill" : "bookmark").foregroundStyle(on ? Color.kesar : Color.faint)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(on ? T("saved_item") : T("save_item"))
    }
}

struct LessonRow: View {
    @Environment(Store.self) private var store
    let lesson: Lesson
    var body: some View {
        let s = store.lessonState(lesson)
        HStack(spacing: 12) {
            NavigationLink(value: lesson) {
                HStack(spacing: 12) {
                    LessonBadge(state: s, label: D(lesson.id))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lesson.title).font(.ui(17, .medium)).foregroundStyle(Color.ink)
                        Text(T("lesson_n", ["n": lesson.id]) + " · " + Content.script(lesson.guided.script).name + " · " + T("min_short", ["n": Int(lesson.guided.min)]) + (s == .next ? " · " + T("up_next") : ""))
                            .font(.ui(12)).foregroundStyle(Color.muted)
                    }
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)
            .disabled(s == .locked)
            SaveButton(id: lesson.id)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
        .opacity(s == .locked ? 0.55 : 1)
    }
}

struct ReferencesView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(text: T("refs_title"))
            Text(T("refs_sub")).font(.ui(15)).foregroundStyle(Color.muted)
            ForEach(Array(Content.course.books.enumerated()), id: \.offset) { i, b in
                HStack(alignment: .top, spacing: 12) {
                    Text(D(i + 1)).font(.ui(14, .semibold)).foregroundStyle(Color.sageDeep).frame(width: 28)
                    VStack(alignment: .leading) {
                        Text(b.t).font(.ui(17, .medium))
                        Text(b.a + " · " + T("level", ["n": b.lvl])).font(.ui(13)).foregroundStyle(Color.muted)
                    }
                }
            }
            Text(T("refs_note")).font(.ui(13)).foregroundStyle(Color.muted)
            SectionTitle(text: T("refs_primary"))
            ForEach(TA("refs_primary_list"), id: \.self) { Text("• " + $0).font(.ui(15)) }
            SectionTitle(text: T("refs_modern"))
            Text(T("refs_modern_note")).font(.ui(15))
        }
    }
}
