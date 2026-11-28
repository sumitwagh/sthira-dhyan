import SwiftUI

@main
struct SthiraApp: App {
    @State private var store = Store()
    @State private var router = Router()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .task { await store.cloud.sync() }
                .onChange(of: phase) { _, p in if p == .active { Task { await store.cloud.sync() } } }
                .environment(store)
                .environment(router)
                .tint(Color.sage)
                .font(.ui())
        }
    }
}

/// App-wide navigation state: which tab, and which full-screen session is open.
@MainActor
@Observable
final class Router {
    enum Tab: Hashable { case today, learn, wisdom, practice, progress }
    var tab: Tab = .today
    var guided: GuidedRequest?
    var timer: TimerRequest?
    var finished: FinishedSession?
    var showSettings = false
    var showJournal = false

    func play(_ script: String, _ minutes: Double, lesson: String? = nil) {
        guided = GuidedRequest(script: script, minutes: minutes, lessonId: lesson)
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        Group {
            if !store.cloud.signedIn {
                AuthGateView()
            } else if store.state.onboarded {
                TabView(selection: $router.tab) {
                    NavigationStack { TodayView() }
                        .tabItem { Label(T("nav_today"), systemImage: "sun.max") }.tag(Router.Tab.today)
                    NavigationStack { CourseView() }
                        .tabItem { Label(T("nav_learn"), systemImage: "book") }.tag(Router.Tab.learn)
                    NavigationStack { WisdomView() }
                        .tabItem { Label(T("nav_wisdom"), systemImage: "flame") }.tag(Router.Tab.wisdom)
                    NavigationStack { PracticeView() }
                        .tabItem { Label(T("nav_practice"), systemImage: "timer") }.tag(Router.Tab.practice)
                    NavigationStack { ProgressScreen() }
                        .tabItem { Label(T("nav_progress"), systemImage: "chart.bar") }.tag(Router.Tab.progress)
                }
                .id(store.state.lang)   // rebuild every screen in the new language
            } else {
                OnboardingView()
            }
        }
        .background(Color.bg)
        .environment(\.locale, AppLang.locale)
        .fullScreenCover(item: $router.guided) { req in
            GuidedPlayerView(request: req)
        }
        .fullScreenCover(item: $router.timer) { req in
            TimerRunView(request: req)
        }
        .sheet(item: $router.finished) { f in
            FeelSheet(finished: f).presentationDetents([.large])
        }
        .sheet(isPresented: $router.showSettings) { NavigationStack { SettingsView() } }
        .sheet(isPresented: $router.showJournal) { NavigationStack { JournalView() } }
        .overlay(alignment: .bottom) {
            if let t = store.toast { Toast(text: t).padding(.bottom, 90).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .animation(.easeInOut, value: store.toast)
    }
}

/// Shared toolbar: journal + settings.
struct AppToolbar: ToolbarContent {
    @Environment(Router.self) private var router
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { router.showJournal = true } label: { Image(systemName: "book.closed") }
                .accessibilityLabel(T("nav_journal"))
            Button { router.showSettings = true } label: { Image(systemName: "gearshape") }
                .accessibilityLabel(T("nav_settings"))
        }
    }
}

extension View {
    func screen() -> some View {
        self.scrollContentBackground(.hidden).background(Color.bg.ignoresSafeArea())
    }
}
