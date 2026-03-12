import SwiftUI
import SwiftData
import Charts
import AppKit
import UniformTypeIdentifiers

struct HistoryView: View {
    @ObservedObject var engine: PomodoroEngine
    @Query(sort: \FocusSession.startTime, order: .reverse) private var sessions: [FocusSession]
    @State private var exportWindow: NSWindow?
    @State private var exportRange: ExportRangePreset = .all
    @State private var customExportStart = Calendar.current.date(byAdding: .day, value: -6, to: Date()) ?? Date()
    @State private var customExportEnd = Date()

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                headerBar
                summaryHeader

                if !filteredSessions.isEmpty {
                    chartSection
                }

                if sessions.isEmpty {
                    ContentUnavailableView(
                        "还没有专注记录",
                        systemImage: "chart.bar.doc.horizontal",
                        description: Text("完成第一段专注后，这里会自动显示历史数据。")
                    )
                    .frame(maxWidth: .infinity, minHeight: 320)
                } else if groupedSessions.isEmpty {
                    ContentUnavailableView(
                        "所选时间范围内没有记录",
                        systemImage: "calendar.badge.exclamationmark",
                        description: Text("调整导出范围后，这里的历史记录、图表和导出内容会同步更新。")
                    )
                    .frame(maxWidth: .infinity, minHeight: 320)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("历史记录")
                            .font(.title3.bold())

                        List {
                            ForEach(groupedSessions) { group in
                                Section {
                                    ForEach(group.sessions, id: \.id) { session in
                                        row(session)
                                    }
                                } header: {
                                    HStack {
                                        Text(dayTitle(group.day))
                                        Spacer()
                                        Text("共 \(Int(group.totalDuration / 60)) 分钟")
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .frame(minHeight: 320)
                        .listStyle(.inset)
                    }
                }
            }
            .padding(16)
        }
        .background(WindowAccessor(window: $exportWindow))
    }

    private var headerBar: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("专注历史")
                        .font(.title2.bold())
                    Text("查看趋势、导出记录，快速回顾最近的工作节奏。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("导出 CSV") {
                    exportCSV()
                }
                .disabled(filteredSessions.isEmpty || exportWindow == nil)
            }

            HStack(alignment: .center, spacing: 12) {
                Picker("导出范围", selection: $exportRange) {
                    ForEach(ExportRangePreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 150)

                if exportRange == .custom {
                    DatePicker(
                        "开始",
                        selection: $customExportStart,
                        in: ...customExportEnd,
                        displayedComponents: .date
                    )
                    .labelsHidden()

                    Text("至")
                        .foregroundStyle(.secondary)

                    DatePicker(
                        "结束",
                        selection: $customExportEnd,
                        in: customExportStart...,
                        displayedComponents: .date
                    )
                    .labelsHidden()
                }

                Spacer()

                Text(exportRangeSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var summaryHeader: some View {
        HStack(spacing: 12) {
            summaryCard(
                title: "当前状态",
                value: engine.currentState.rawValue,
                subtitle: statusSubtitle
            )
            summaryCard(
                title: rangeSummaryTitle,
                value: "\(filteredSessions.count) 组",
                subtitle: "\(Int(filteredTotalDuration / 60)) 分钟"
            )
            summaryCard(
                title: "全部记录",
                value: "\(sessions.count) 组",
                subtitle: "\(Int(allTotalDuration / 60)) 分钟"
            )
        }
    }

    private var chartSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("数据概览")
                .font(.title3.bold())

            HStack(alignment: .top, spacing: 12) {
                dailyDurationChart
                weekdayAverageChart
            }

            dailySessionCountChart
        }
    }

    private var dailyDurationChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(dailyDurationChartTitle)
                .font(.headline)

            Chart(recentDailyStats) { item in
                BarMark(
                    x: .value("日期", item.label),
                    y: .value("分钟", item.totalMinutes)
                )
                .foregroundStyle(.blue.gradient)
            }
            .chartYAxisLabel("分钟")
            .frame(height: 220)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(cardBackground)
    }

    private var weekdayAverageChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(weekdayChartTitle)
                .font(.headline)

            Chart(weekdayStats) { item in
                SectorMark(
                    angle: .value("分钟", max(item.totalMinutes, 1)),
                    innerRadius: .ratio(0.55),
                    angularInset: 2
                )
                .foregroundStyle(by: .value("星期", item.label))
            }
            .chartLegend(position: .bottom, spacing: 12)
            .frame(height: 220)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(cardBackground)
    }

    private var dailySessionCountChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(dailySessionCountChartTitle)
                .font(.headline)

            Chart(recentSessionCounts) { item in
                LineMark(
                    x: .value("日期", item.label),
                    y: .value("组数", item.sessionCount)
                )
                .foregroundStyle(.green)

                PointMark(
                    x: .value("日期", item.label),
                    y: .value("组数", item.sessionCount)
                )
                .foregroundStyle(.green)
            }
            .chartYAxisLabel("组")
            .frame(height: 220)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(cardBackground)
    }

    private func summaryCard(title: String, value: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.bold())
                .monospacedDigit()
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.secondary.opacity(0.08))
        )
    }

    private func row(_ session: FocusSession) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(timeRangeText(session))
                    .font(.body)
                Text(session.triggerType)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(durationText(session.duration))
                .font(.system(.body, design: .monospaced).weight(.semibold))
                .monospacedDigit()
        }
        .padding(.vertical, 2)
    }

    private var groupedSessions: [DayGroup] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filteredSessions) { session in
            calendar.startOfDay(for: session.startTime)
        }

        return grouped
            .map { DayGroup(day: $0.key, sessions: $0.value.sorted { $0.startTime > $1.startTime }) }
            .sorted { $0.day > $1.day }
    }

    private var statusSubtitle: String {
        switch engine.currentState {
        case .away:
            return "等待下一次专注"
        case .active, .paused, .reminding:
            return "倒计时 \(engine.formattedRemainingDuration)"
        case .stopped:
            return "手动停止，等待开始专注"
        }
    }

    private var allTotalDuration: TimeInterval {
        sessions.reduce(0) { $0 + $1.duration }
    }

    private var filteredTotalDuration: TimeInterval {
        filteredSessions.reduce(0) { $0 + $1.duration }
    }

    private var rangeSummaryTitle: String {
        exportRange == .all ? "当前范围" : exportRange.title
    }

    private var dailyDurationChartTitle: String {
        exportRange == .all ? "最近 7 天专注时长" : "当前范围近 7 天专注时长"
    }

    private var dailySessionCountChartTitle: String {
        exportRange == .all ? "最近 14 天专注组数" : "当前范围近 14 天专注组数"
    }

    private var weekdayChartTitle: String {
        exportRange == .all ? "工作日平均时长" : "当前范围工作日分布"
    }

    private var recentDailyStats: [ChartPoint] {
        buildDailyStats(days: 7)
    }

    private var recentSessionCounts: [ChartPoint] {
        buildDailyStats(days: 14)
    }

    private var weekdayStats: [ChartPoint] {
        let symbols = Calendar.current.shortWeekdaySymbols
        let grouped = Dictionary(grouping: filteredSessions) { session in
            Calendar.current.component(.weekday, from: session.startTime)
        }

        return (1...7).map { weekday in
            let items = grouped[weekday] ?? []
            let totalMinutes = items.reduce(0.0) { $0 + ($1.duration / 60) }
            return ChartPoint(
                label: symbols[weekday - 1],
                totalMinutes: totalMinutes,
                sessionCount: items.count
            )
        }
    }

    private var filteredSessions: [FocusSession] {
        guard let dateInterval = selectedDateInterval else { return sessions }
        return sessions.filter { session in
            session.startTime >= dateInterval.start && session.startTime < dateInterval.end
        }
    }

    private var exportRangeSummary: String {
        let count = filteredSessions.count
        let duration = Int(filteredTotalDuration / 60)
        return "当前范围 \(count) 组 · \(duration) 分钟"
    }

    private var selectedDateInterval: DateInterval? {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Date())

        switch exportRange {
        case .all:
            return nil
        case .last7Days:
            guard let start = calendar.date(byAdding: .day, value: -6, to: todayStart),
                  let end = calendar.date(byAdding: .day, value: 1, to: todayStart) else {
                return nil
            }
            return DateInterval(start: start, end: end)
        case .last30Days:
            guard let start = calendar.date(byAdding: .day, value: -29, to: todayStart),
                  let end = calendar.date(byAdding: .day, value: 1, to: todayStart) else {
                return nil
            }
            return DateInterval(start: start, end: end)
        case .thisMonth:
            guard let monthInterval = calendar.dateInterval(of: .month, for: Date()) else {
                return nil
            }
            return monthInterval
        case .custom:
            let start = calendar.startOfDay(for: customExportStart)
            guard let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: customExportEnd)) else {
                return nil
            }
            return DateInterval(start: start, end: end)
        }
    }

    private var chartReferenceDate: Date {
        let calendar = Calendar.current
        if exportRange == .custom {
            return calendar.startOfDay(for: customExportEnd)
        }
        if let latestSelectedDate = filteredSessions.first?.startTime {
            return calendar.startOfDay(for: latestSelectedDate)
        }
        return calendar.startOfDay(for: Date())
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.secondary.opacity(0.08))
    }

    private func buildDailyStats(days: Int) -> [ChartPoint] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filteredSessions) { session in
            calendar.startOfDay(for: session.startTime)
        }

        return (0..<days).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: chartReferenceDate) else {
                return nil
            }
            let startOfDay = calendar.startOfDay(for: day)
            let items = grouped[startOfDay] ?? []
            return ChartPoint(
                label: Self.chartDayFormatter.string(from: startOfDay),
                totalMinutes: items.reduce(0.0) { $0 + ($1.duration / 60) },
                sessionCount: items.count
            )
        }
    }

    private func exportCSV() {
        guard let exportWindow else { return }

        let rows = filteredSessions.map {
            ExportSessionRow(
                id: $0.id.uuidString,
                startTime: $0.startTime,
                endTime: $0.endTime,
                duration: $0.duration,
                triggerType: $0.triggerType
            )
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let fileName = "AutoPomodoro-History-\(exportRange.fileNameToken)-\(formatter.string(from: Date()))"

        Task { @MainActor in
            await FocusSessionExporter.export(rows: rows, defaultFileName: fileName, for: exportWindow)
        }
    }

    private func dayTitle(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "今天" }
        if calendar.isDateInYesterday(day) { return "昨天" }
        return Self.dayFormatter.string(from: day)
    }

    private func timeRangeText(_ session: FocusSession) -> String {
        let start = Self.timeFormatter.string(from: session.startTime)
        let end = Self.timeFormatter.string(from: session.endTime)
        return "\(start) - \(end)"
    }

    private func durationText(_ duration: TimeInterval) -> String {
        let totalSeconds = Int(duration)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let chartDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM/dd"
        return formatter
    }()
}

private struct DayGroup: Identifiable {
    let day: Date
    let sessions: [FocusSession]

    var id: Date { day }
    var totalDuration: TimeInterval {
        sessions.reduce(0) { $0 + $1.duration }
    }
}

private struct ChartPoint: Identifiable {
    let id = UUID()
    let label: String
    let totalMinutes: Double
    let sessionCount: Int
}

private struct WindowAccessor: NSViewRepresentable {
    @Binding var window: NSWindow?

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            window = view.window
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if window !== nsView.window {
                window = nsView.window
            }
        }
    }
}

private enum ExportRangePreset: String, CaseIterable, Identifiable {
    case last7Days
    case last30Days
    case thisMonth
    case all
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .last7Days:
            return "最近 7 天"
        case .last30Days:
            return "最近 30 天"
        case .thisMonth:
            return "本月"
        case .all:
            return "全部记录"
        case .custom:
            return "自定义"
        }
    }

    var fileNameToken: String {
        switch self {
        case .last7Days:
            return "last-7-days"
        case .last30Days:
            return "last-30-days"
        case .thisMonth:
            return "this-month"
        case .all:
            return "all"
        case .custom:
            return "custom"
        }
    }
}

struct ExportSessionRow {
    let id: String
    let startTime: Date
    let endTime: Date
    let duration: TimeInterval
    let triggerType: String
}

enum FocusSessionExporter {
    @MainActor
    static func export(rows: [ExportSessionRow], defaultFileName: String, for window: NSWindow) async {
        let panel = NSSavePanel()
        panel.title = "导出 CSV"
        panel.message = "导出专注历史记录为 CSV 文件。"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = "\(defaultFileName).csv"
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first

        let response = await panel.beginSheetModal(for: window)
        guard response == .OK, let url = panel.url else { return }

        do {
            try makeCSV(from: rows).write(to: url, atomically: true, encoding: .utf8)
        } catch {
            let alert = NSAlert(error: error)
            _ = await alert.beginSheetModal(for: window)
        }
    }

    static func makeCSV(from rows: [ExportSessionRow]) -> String {
        let escapeCSVField: (String) -> String = { value in
            guard value.contains(",") || value.contains("\n") || value.contains("\"") else {
                return value
            }

            let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }

        let header = "id,start_time,end_time,duration_seconds,duration_minutes,trigger_type"
        let body = rows.map { row in
            [
                row.id,
                isoFormatter.string(from: row.startTime),
                isoFormatter.string(from: row.endTime),
                String(Int(row.duration)),
                String(format: "%.2f", row.duration / 60),
                row.triggerType
            ]
            .map(escapeCSVField)
            .joined(separator: ",")
        }

        return ([header] + body).joined(separator: "\n")
    }

    private static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
}
