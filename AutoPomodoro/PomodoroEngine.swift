import SwiftUI
import AppKit
import CoreGraphics
import Combine
import SwiftData
import OSLog

final class PomodoroEngine: ObservableObject {
    enum EngineState: String {
        case active = "专注中"
        case paused = "短暂停顿"
        case away = "已休息"
        case reminding = "提醒中"
        case stopped = "已停止"
    }

    private enum SuspensionReason: Hashable {
        case systemSleep
        case displaySleep
        case screenLock
    }

    @Published var currentState: EngineState = .away
    @Published var focusDuration: TimeInterval = 0
    @Published var idleTime: TimeInterval = 0

    static let targetFocusTimeKey = "settings.targetFocusTime"
    static let pauseToleranceKey = "settings.pauseTolerance"
    static let resetThresholdKey = "settings.resetThreshold"
    static let minimumRecordDurationKey = "settings.minimumRecordDuration"

    static let defaultTargetFocusTime: TimeInterval = 45 * 60
    static let defaultPauseTolerance: TimeInterval = 3 * 60
    static let defaultResetThreshold: TimeInterval = 10 * 60
    static let defaultMinimumRecordDuration: TimeInterval = 5 * 60

    private(set) var targetFocusTime: TimeInterval
    private(set) var pauseTolerance: TimeInterval
    private(set) var resetThreshold: TimeInterval
    private(set) var minimumRecordDuration: TimeInterval

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "AutoPomodoro",
        category: "PomodoroEngine"
    )

    private var timer: Timer?
    private let anyInputEventType = CGEventType(rawValue: UInt32.max)!
    private let reminderWindowManager = ReminderWindowManager.shared
    private var willSleepObserver: NSObjectProtocol?
    private var didWakeObserver: NSObjectProtocol?
    private var screensDidSleepObserver: NSObjectProtocol?
    private var screensDidWakeObserver: NSObjectProtocol?
    private var screenLockedObserver: NSObjectProtocol?
    private var screenUnlockedObserver: NSObjectProtocol?
    private var focusStartTime: Date?
    private var awayStartedAt: Date?
    private var resumableFocusDuration: TimeInterval?
    private var resumableFocusStartTime: Date?
    private var suspensionReasons = Set<SuspensionReason>()
    private let modelContext: ModelContext?
    
    init(modelContext: ModelContext? = nil) {
        self.modelContext = modelContext
        let values = Self.loadThresholdsFromDefaults()
        self.targetFocusTime = values.targetFocusTime
        self.pauseTolerance = values.pauseTolerance
        self.resetThreshold = values.resetThreshold
        self.minimumRecordDuration = values.minimumRecordDuration

        registerSystemSuspendObservers()
        start()
        updateDockBadge()
    }

    deinit {
        unregisterSystemSuspendObservers()
        stop()
    }
    
    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.current.add(timer!, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        idleTime = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: anyInputEventType)

        switch currentState {
        case .active:
            if idleTime >= resetThreshold {
                resetToAway(trigger: .auto)
            } else if idleTime >= pauseTolerance {
                currentState = .paused
            } else {
                focusDuration += 1
                if focusDuration >= targetFocusTime {
                    currentState = .reminding
                    showReminder()
                }
            }

        case .paused:
            if idleTime < pauseTolerance {
                currentState = .active
            } else if idleTime >= resetThreshold {
                resetToAway(trigger: .auto)
            }

        case .away:
            let awayElapsed = awayDuration
            // 休息时长不足时，无论是否有输入都保持在 Away，确保休息阈值生效
            if awayElapsed < resetThreshold {
                break
            }

            // 到达最短休息时长后，检测到操作则回到专注
            if idleTime < pauseTolerance {
                currentState = .active
                focusDuration = 0
                focusStartTime = Date()
                awayStartedAt = nil
                logger.info("检测到动作，从 Away 唤醒，开始专注。")
            }

        case .reminding:
            if idleTime >= resetThreshold {
                resetToAway(trigger: .auto)
            }

        case .stopped:
            break
        }
        
        updateDockBadge()
    }

    func resetToAway(trigger: FocusSession.TriggerType) {
        if currentState != .away {
            logger.info("触发 Away，专注时长清零，等待下一次唤醒。")
        }

        let now = Date()
        persistFocusSessionIfNeeded(trigger: trigger, endedAt: now)
        reminderWindowManager.close()
        currentState = .away
        awayStartedAt = computeAwayStartTime(trigger: trigger, now: now)
        focusDuration = 0
        focusStartTime = nil
        updateDockBadge()
    }

    func startFocusManually() {
        logger.info("用户手动开始专注。")
        reminderWindowManager.close()
        resumableFocusDuration = nil
        resumableFocusStartTime = nil
        currentState = .active
        focusDuration = 0
        focusStartTime = Date()
        awayStartedAt = nil
        updateDockBadge()
    }

    func stopFocusManually() {
        logger.info("用户手动停止专注（可继续）。")
        // 停止用于“临时中断”，保留进度，供后续继续。
        resumableFocusDuration = focusDuration
        resumableFocusStartTime = focusStartTime
        reminderWindowManager.close()
        currentState = .stopped
        focusStartTime = nil
        awayStartedAt = nil
        updateDockBadge()
    }

    func resumeFocusManually() {
        guard currentState == .stopped else { return }

        let resumedDuration = max(resumableFocusDuration ?? focusDuration, 0)
        logger.info("用户手动继续专注，恢复时长 \(Int(resumedDuration)) 秒。")
        reminderWindowManager.close()
        currentState = .active
        focusDuration = resumedDuration
        focusStartTime = resumableFocusStartTime ?? Date().addingTimeInterval(-resumedDuration)
        awayStartedAt = nil
        resumableFocusDuration = nil
        resumableFocusStartTime = nil
        updateDockBadge()
    }

    func restartFocusManually() {
        logger.info("用户手动重置并重新开始专注。")
        reminderWindowManager.close()
        currentState = .active
        focusDuration = 0
        focusStartTime = Date()
        awayStartedAt = nil
        resumableFocusDuration = nil
        resumableFocusStartTime = nil
        updateDockBadge()
    }

    private func showReminder() {
        logger.notice("触发提醒，已专注 \(Int(self.focusDuration)) 秒。")
        reminderWindowManager.show { [weak self] in
            self?.resetToAway(trigger: .manual)
        }
    }

    var remainingDuration: TimeInterval {
        max(targetFocusTime - focusDuration, 0)
    }

    var restRemainingDuration: TimeInterval {
        max(resetThreshold - awayDuration, 0)
    }

    var formattedRemainingDuration: String {
        format(duration: remainingDuration)
    }

    var formattedRestRemainingDuration: String {
        format(duration: restRemainingDuration)
    }

    var formattedElapsedDuration: String {
        format(duration: focusDuration)
    }

    // 向后兼容旧引用，默认返回倒计时格式
    var formattedDuration: String {
        formattedRemainingDuration
    }

    private func dockBadgeDuration(for duration: TimeInterval) -> String {
        let totalSeconds = Int(max(duration, 0))
        if totalSeconds < 60 {
            return "\(totalSeconds)s"
        }

        let minutes = totalSeconds / 60
        if minutes < 1000 {
            return "\(minutes)m"
        }

        return "999+"
    }

    private func updateDockBadge() {
        // Dock badge 适合短文本，长字符串或复杂字符在部分系统版本上可能不显示
        let badgeText: String?
        let overlayText: String?
        switch currentState {
        case .active:
            badgeText = dockBadgeDuration(for: remainingDuration)
            overlayText = formattedRemainingDuration
        case .paused:
            badgeText = "II"
            overlayText = formattedRemainingDuration
        case .away:
            let restRemaining = restRemainingDuration
            if restRemaining > 0 {
                badgeText = dockBadgeDuration(for: restRemaining)
                overlayText = formattedRestRemainingDuration
            } else {
                badgeText = nil
                overlayText = nil
            }
        case .reminding:
            badgeText = "!"
            overlayText = formattedRemainingDuration
        case .stopped:
            badgeText = nil
            overlayText = "STOP"
        }

        DispatchQueue.main.async {
            let baseIcon = self.defaultDockIcon
            NSApplication.shared.dockTile.badgeLabel = badgeText
            if let overlayText {
                NSApplication.shared.applicationIconImage = self.makeDockIcon(baseIcon: baseIcon, with: overlayText)
            } else {
                NSApplication.shared.applicationIconImage = baseIcon
            }
            NSApplication.shared.dockTile.display()
        }
    }

    private var defaultDockIcon: NSImage {
        NSImage(named: NSImage.applicationIconName) ?? NSApplication.shared.applicationIconImage
    }

    private func makeDockIcon(baseIcon: NSImage, with overlayText: String) -> NSImage {
        let size = baseIcon.size
        let image = NSImage(size: size)
        image.lockFocus()

        baseIcon.draw(in: NSRect(origin: .zero, size: size))

        let badgeHeight = size.height * 0.28
        let badgeRect = NSRect(
            x: size.width * 0.08,
            y: size.height * 0.06,
            width: size.width * 0.84,
            height: badgeHeight
        )

        let badgePath = NSBezierPath(
            roundedRect: badgeRect,
            xRadius: badgeHeight * 0.36,
            yRadius: badgeHeight * 0.36
        )
        NSColor(calibratedWhite: 0.08, alpha: 0.78).setFill()
        badgePath.fill()

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center

        let textAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: size.height * 0.16, weight: .bold),
            .foregroundColor: NSColor.white,
            .paragraphStyle: paragraphStyle
        ]

        let attributedText = NSAttributedString(string: overlayText, attributes: textAttributes)
        let textSize = attributedText.size()
        let textRect = NSRect(
            x: badgeRect.midX - textSize.width / 2,
            y: badgeRect.midY - textSize.height / 2,
            width: textSize.width,
            height: textSize.height
        )
        attributedText.draw(in: textRect)

        image.unlockFocus()
        return image
    }

    private func persistFocusSessionIfNeeded(trigger: FocusSession.TriggerType, endedAt: Date) {
        guard focusDuration >= minimumRecordDuration else { return }
        guard let modelContext else {
            logger.warning("未注入 ModelContext，本次专注记录不会持久化。")
            return
        }

        let computedStartTime = focusStartTime ?? endedAt.addingTimeInterval(-focusDuration)
        let session = FocusSession(
            startTime: computedStartTime,
            endTime: endedAt,
            duration: focusDuration,
            triggerType: trigger
        )

        modelContext.insert(session)
        do {
            try modelContext.save()
            logger.info("已记录专注 \(Int(session.duration)) 秒，触发类型：\(session.triggerType, privacy: .public)。")
        } catch {
            logger.error("保存专注记录失败：\(error.localizedDescription, privacy: .public)")
        }
    }

    func updateThresholds(
        targetFocusTime: TimeInterval,
        pauseTolerance: TimeInterval,
        resetThreshold: TimeInterval,
        minimumRecordDuration: TimeInterval
    ) {
        self.targetFocusTime = max(60, targetFocusTime)
        self.pauseTolerance = max(30, pauseTolerance)
        self.resetThreshold = max(self.pauseTolerance + 30, resetThreshold)
        self.minimumRecordDuration = max(30, minimumRecordDuration)
    }

    private static func loadThresholdsFromDefaults() -> (
        targetFocusTime: TimeInterval,
        pauseTolerance: TimeInterval,
        resetThreshold: TimeInterval,
        minimumRecordDuration: TimeInterval
    ) {
        let defaults = UserDefaults.standard
        let targetFocusTime = defaults.double(forKey: targetFocusTimeKey)
        let pauseTolerance = defaults.double(forKey: pauseToleranceKey)
        let resetThreshold = defaults.double(forKey: resetThresholdKey)
        let minimumRecordDuration = defaults.double(forKey: minimumRecordDurationKey)

        let target = targetFocusTime > 0 ? targetFocusTime : defaultTargetFocusTime
        let pause = pauseTolerance > 0 ? pauseTolerance : defaultPauseTolerance
        let reset = resetThreshold > 0 ? resetThreshold : defaultResetThreshold
        let minRecord = minimumRecordDuration > 0 ? minimumRecordDuration : defaultMinimumRecordDuration

        return (
            targetFocusTime: target,
            pauseTolerance: pause,
            resetThreshold: max(reset, pause + 30),
            minimumRecordDuration: minRecord
        )
    }

    private func format(duration: TimeInterval) -> String {
        let totalSeconds = max(Int(duration), 0)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private var awayDuration: TimeInterval {
        // 首次启动还没有休息起点时，允许立即进入专注。
        guard let awayStartedAt else { return resetThreshold }
        return Date().timeIntervalSince(awayStartedAt)
    }

    private func computeAwayStartTime(trigger: FocusSession.TriggerType, now: Date) -> Date {
        // 自动触发通常意味着已经闲置了一段时间，允许把已闲置时长计入休息时长
        if trigger == .auto {
            let inferredStart = now.addingTimeInterval(-idleTime)
            return min(inferredStart, now)
        }

        // 手动触发（点击“开始休息”）从当前时刻开始计休息时长
        return now
    }

    private func registerSystemSuspendObservers() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        let distributedCenter = DistributedNotificationCenter.default()

        willSleepObserver = workspaceCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleWillSleep()
        }

        didWakeObserver = workspaceCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleDidWake()
        }

        screensDidSleepObserver = workspaceCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleScreensDidSleep()
        }

        screensDidWakeObserver = workspaceCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleScreensDidWake()
        }

        screenLockedObserver = distributedCenter.addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleScreenLocked()
        }

        screenUnlockedObserver = distributedCenter.addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleScreenUnlocked()
        }
    }

    private func unregisterSystemSuspendObservers() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        let distributedCenter = DistributedNotificationCenter.default()
        if let willSleepObserver {
            workspaceCenter.removeObserver(willSleepObserver)
            self.willSleepObserver = nil
        }
        if let didWakeObserver {
            workspaceCenter.removeObserver(didWakeObserver)
            self.didWakeObserver = nil
        }
        if let screensDidSleepObserver {
            workspaceCenter.removeObserver(screensDidSleepObserver)
            self.screensDidSleepObserver = nil
        }
        if let screensDidWakeObserver {
            workspaceCenter.removeObserver(screensDidWakeObserver)
            self.screensDidWakeObserver = nil
        }
        if let screenLockedObserver {
            distributedCenter.removeObserver(screenLockedObserver)
            self.screenLockedObserver = nil
        }
        if let screenUnlockedObserver {
            distributedCenter.removeObserver(screenUnlockedObserver)
            self.screenUnlockedObserver = nil
        }
    }

    private func handleWillSleep() {
        suspendTracking(for: .systemSleep, message: "系统将进入睡眠，自动停止当前专注。")
    }

    private func handleDidWake() {
        resumeTracking(for: .systemSleep, message: "系统已唤醒。")
    }

    private func handleScreensDidSleep() {
        suspendTracking(for: .displaySleep, message: "检测到屏幕进入睡眠，已暂停计时。")
    }

    private func handleScreensDidWake() {
        resumeTracking(for: .displaySleep, message: "检测到屏幕唤醒。")
    }

    private func handleScreenLocked() {
        suspendTracking(for: .screenLock, message: "检测到锁屏，已暂停计时。")
    }

    private func handleScreenUnlocked() {
        resumeTracking(for: .screenLock, message: "检测到解锁。")
    }

    private func suspendTracking(for reason: SuspensionReason, message: String) {
        let inserted = suspensionReasons.insert(reason).inserted
        guard inserted else { return }

        logger.notice("\(message, privacy: .public)")
        guard suspensionReasons.count == 1 else { return }

        stop()
        resetToAway(trigger: .auto)
    }

    private func resumeTracking(for reason: SuspensionReason, message: String) {
        guard suspensionReasons.remove(reason) != nil else { return }

        logger.notice("\(message, privacy: .public)")
        guard suspensionReasons.isEmpty else { return }

        start()
    }
}
