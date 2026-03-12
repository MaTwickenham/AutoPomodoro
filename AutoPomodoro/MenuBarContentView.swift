import SwiftUI
import SwiftData
import AppKit

struct MenuBarContentView: View {
    @ObservedObject var engine: PomodoroEngine
    let onForceRest: () -> Void
    let onStartFocus: () -> Void
    let onStopFocus: () -> Void
    let onResumeFocus: () -> Void
    let onRestartFocus: () -> Void

    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    @Query(sort: \FocusSession.startTime, order: .reverse) private var sessions: [FocusSession]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("状态: \(engine.currentState.rawValue)")
                .font(.headline)

            Text("闲置: \(Int(engine.idleTime)) 秒")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("今日专注: \(todaySessionCount) 组 · \(todayTotalMinutes) 分钟")
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            Button("打开历史面板") {
                NSApplication.shared.activate(ignoringOtherApps: true)
                openWindow(id: AutoPomodoroApp.dashboardWindowID)
            }

            Button("偏好设置") {
                NSApplication.shared.activate(ignoringOtherApps: true)
                openSettings()
            }

            if engine.currentState == .stopped {
                Button("继续专注") {
                    onResumeFocus()
                }
            } else if engine.currentState == .away {
                Button("开始专注") {
                    onStartFocus()
                }
            } else {
                Button("停止专注") {
                    onStopFocus()
                }
            }

            if engine.currentState != .away {
                Button("重置并重新开始") {
                    onRestartFocus()
                }
            }

            Button("强制休息") {
                onForceRest()
            }

            Button("退出") {
                NSApplication.shared.terminate(nil)
            }
        }
        .padding()
        .frame(width: 260)
    }

    private var todaySessionCount: Int {
        sessions.filter { Calendar.current.isDateInToday($0.startTime) }.count
    }

    private var todayTotalMinutes: Int {
        let totalDuration = sessions
            .filter { Calendar.current.isDateInToday($0.startTime) }
            .reduce(0) { $0 + $1.duration }
        return Int(totalDuration / 60)
    }
}
