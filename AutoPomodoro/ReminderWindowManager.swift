import AppKit
import SwiftUI

final class ReminderWindowManager {
    static let shared = ReminderWindowManager()

    private var panel: NSPanel?
    private var localKeyMonitor: Any?
    private var globalKeyMonitor: Any?
    private var confirmHandler: (() -> Void)?

    private init() {}

    func show(onConfirmRest: @escaping () -> Void) {
        DispatchQueue.main.async {
            self.showOnMain(onConfirmRest: onConfirmRest)
        }
    }

    func close() {
        DispatchQueue.main.async {
            self.closeOnMain()
        }
    }

    private func showOnMain(onConfirmRest: @escaping () -> Void) {
        confirmHandler = onConfirmRest

        if let panel {
            panel.center()
            panel.orderFrontRegardless()
            installKeyMonitors()
            return
        }

        let panel = ReminderPanel(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 250),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = false
        panel.animationBehavior = .alertPanel

        let rootView = FloatingReminderPanel { [weak self] in
            self?.confirmRest()
        }
        let hostingController = NSHostingController(rootView: rootView)
        panel.contentViewController = hostingController

        self.panel = panel
        installKeyMonitors()
        panel.center()
        panel.orderFrontRegardless()
    }

    private func closeOnMain() {
        removeKeyMonitors()
        panel?.orderOut(nil)
        panel = nil
        confirmHandler = nil
    }

    private func confirmRest() {
        if !Thread.isMainThread {
            DispatchQueue.main.async {
                self.confirmRest()
            }
            return
        }

        guard let confirmHandler else { return }
        closeOnMain()
        confirmHandler()
    }

    private func installKeyMonitors() {
        removeKeyMonitors()

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            guard !event.isARepeat, self.isSpaceKey(event) else { return event }
            self.confirmRest()
            return nil
        }

        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return }
            guard !event.isARepeat, self.isSpaceKey(event) else { return }
            self.confirmRest()
        }
    }

    private func removeKeyMonitors() {
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
    }

    private func isSpaceKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        return event.keyCode == 49 && flags.isEmpty
    }
}

private final class ReminderPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
