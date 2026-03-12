import SwiftUI
import SwiftData
import AppKit

// 确保 AppDelegate 在最早期接管应用权限
class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 强制告诉 macOS：我是一个常规应用，必须给我显示 Dock 图标！
        NSApp.setActivationPolicy(.regular)
    }
}

@main
struct AutoPomodoroApp: App {
    static let dashboardWindowID = "dashboard"

    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    private let modelContainer: ModelContainer
    @StateObject private var engine: PomodoroEngine

    init() {
        let container: ModelContainer
        do {
            container = try ModelContainer(for: FocusSession.self)
        } catch {
            fatalError("初始化 SwiftData 容器失败: \(error)")
        }
        modelContainer = container
        _engine = StateObject(wrappedValue: PomodoroEngine(modelContext: container.mainContext))
    }

    var body: some Scene {
        Window("AutoPomodoro", id: Self.dashboardWindowID) {
            HistoryView(engine: engine)
                .frame(minWidth: 720, minHeight: 480)
        }
        .modelContainer(modelContainer)

        MenuBarExtra {
            MenuBarContentView(
                engine: engine,
                onForceRest: { engine.resetToAway(trigger: .manual) },
                onStartFocus: { engine.startFocusManually() },
                onStopFocus: { engine.stopFocusManually() },
                onResumeFocus: { engine.resumeFocusManually() },
                onRestartFocus: { engine.restartFocusManually() }
            )
            .modelContainer(modelContainer)
        } label: {
            menuBarLabel
        }

        Settings {
            SettingsView(engine: engine)
        }
    }

    private var menuBarLabel: some View {
        HStack(spacing: 4) {
            Image(systemName: menuBarIconName)
                .imageScale(.small)
            Text(menuBarTitle)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .monospacedDigit()
        }
        .fixedSize()
    }

    private var menuBarTitle: String {
        switch engine.currentState {
        case .active, .paused, .reminding:
            return engine.formattedRemainingDuration
        case .away:
            return engine.restRemainingDuration > 0
                ? "休 \(engine.formattedRestRemainingDuration)"
                : "休息"
        case .stopped:
            return "停止"
        }
    }

    private var menuBarIconName: String {
        switch engine.currentState {
        case .active:
            return "timer"
        case .paused:
            return "pause.circle"
        case .away:
            return "cup.and.saucer"
        case .reminding:
            return "exclamationmark.triangle.fill"
        case .stopped:
            return "stop.circle"
        }
    }
}
