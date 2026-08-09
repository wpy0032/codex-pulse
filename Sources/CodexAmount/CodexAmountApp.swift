import AppKit
import Combine
import SwiftUI

extension Notification.Name {
    static let codexAmountFullQuit = Notification.Name("CodexAmountFullQuit")
}

@main
struct CodexAmountApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem?
    private var detailsPopover: NSPopover?
    private var dashboardWindow: NSWindow?
    private var store: UsageStore?
    private var cancellables = Set<AnyCancellable>()
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var allowFullTermination = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.applicationIconImage = NSImage(named: "AppIcon")

        let store = UsageStore()
        self.store = store
        installStatusItem(store: store)
        installDetailsPopover(store: store)
        installDashboardWindow(store: store)
        observeFullQuitRequest()
        showDashboard()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showDashboard()
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard allowFullTermination else {
            hideForegroundApp()
            return .terminateCancel
        }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopDismissMonitors()
    }

    func popoverDidClose(_ notification: Notification) {
        stopDismissMonitors()
    }

    private func installStatusItem(store: UsageStore) {
        // 固定宽度，使图标 + 数字的菜单栏占位不因 1% / 100% / 余额长短而变化。
        let item = NSStatusBar.system.statusItem(withLength: 50)
        statusItem = item

        guard let button = item.button else { return }
        button.image = progressImage(usedPercent: 0)
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .bold)
        button.alignment = .left
        button.title = "…"
        button.toolTip = "Agent Pulse 正在读取"
        button.target = self
        button.action = #selector(statusItemClicked)

        Publishers.CombineLatest4(
            store.$agents,
            store.$errorMessage,
            store.$isRefreshing,
            store.$menubarMode
        )
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _, _, _ in
                self?.updateStatusItem()
            }
            .store(in: &cancellables)
    }

    private func installDashboardWindow(store: UsageStore) {
        let content = NSHostingController(rootView: UsageView(store: store))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 350, height: 430),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.contentViewController = content
        window.setContentSize(NSSize(width: 350, height: 430))
        window.minSize = NSSize(width: 350, height: 430)
        window.maxSize = NSSize(width: 350, height: 430)
        window.isReleasedWhenClosed = false
        window.center()
        dashboardWindow = window
    }

    private func installDetailsPopover(store: UsageStore) {
        let content = NSHostingController(rootView: UsageView(store: store))
        let popover = NSPopover()
        popover.contentSize = NSSize(width: 350, height: 430)
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentViewController = content
        detailsPopover = popover
    }

    private func observeFullQuitRequest() {
        NotificationCenter.default.publisher(for: .codexAmountFullQuit)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.allowFullTermination = true
                NSApplication.shared.terminate(nil)
            }
            .store(in: &cancellables)
    }

    private func updateStatusItem() {
        guard let button = statusItem?.button, let store else { return }
        let isRefreshing = store.isRefreshing

        if !store.agents.isEmpty {
            // 环形图标随数值变色/变填充；状态栏项宽度固定（见 installStatusItem），不因数字长短而跳动。
            let ringPercent = store.menubarPercent ?? store.worst?.percent ?? 0
            button.image = progressImage(usedPercent: ringPercent)
            button.title = store.menubarTitle
            let syncText = store.lastSyncedAt.map {
                "，同步于 \($0.formatted(.relative(presentation: .named)))"
            } ?? ""
            button.toolTip = isRefreshing
                ? "Agent Pulse：正在同步"
                : "Agent Pulse：\(store.menubarTitle)\(syncText)"
        } else if store.errorMessage != nil {
            button.image = progressImage(usedPercent: 0)
            button.title = "—"
            button.toolTip = isRefreshing
                ? "Agent Pulse：正在同步"
                : "Agent Pulse 暂不可用，点击查看详情"
        } else {
            button.image = progressImage(usedPercent: 0)
            button.title = "…"
            button.toolTip = "Agent Pulse 正在读取"
        }
    }

    private func progressImage(usedPercent: Double) -> NSImage {
        let clamped = max(0, min(100, usedPercent))
        let size = NSSize(width: 18, height: 18)
        let tint: NSColor
        switch clamped {
        case 90...:
            tint = .systemRed
        case 65...:
            tint = .systemOrange
        default:
            tint = .systemGreen
        }

        let image = NSImage(size: size, flipped: false) { _ in
            let center = NSPoint(x: size.width / 2, y: size.height / 2)
            let radius: CGFloat = 6.6

            // 背景轨道环（细、低对比）
            let track = NSBezierPath()
            track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
            track.lineWidth = 2.4
            NSColor.labelColor.withAlphaComponent(0.25).setStroke()
            track.stroke()

            if clamped > 0 {
                let progress = NSBezierPath()
                progress.appendArc(
                    withCenter: center,
                    radius: radius,
                    startAngle: 90,
                    endAngle: 90 - CGFloat(clamped / 100 * 360),
                    clockwise: true
                )
                progress.lineCapStyle = .round

                // 软底描边，保证彩色弧在亮/暗菜单栏上都清晰。
                progress.lineWidth = 3.8
                NSColor.windowBackgroundColor.withAlphaComponent(0.9).setStroke()
                progress.stroke()

                progress.lineWidth = 2.6
                tint.setStroke()
                progress.stroke()
            }
            return true
        }
        image.accessibilityDescription = "Agent Pulse 已用 \(Int(clamped.rounded()))%"
        image.isTemplate = false
        return image
    }

    @objc private func statusItemClicked() {
        guard let button = statusItem?.button,
              let popover = detailsPopover else { return }

        if popover.isShown {
            popover.performClose(nil)
        } else {
            store?.refresh()
            popover.show(
                relativeTo: button.bounds,
                of: button,
                preferredEdge: .minY
            )
            DispatchQueue.main.async { [weak self] in
                self?.startDismissMonitors()
            }
        }
    }

    private func showDashboard() {
        guard let window = dashboardWindow else { return }
        store?.refresh()
        NSApplication.shared.setActivationPolicy(.regular)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    private func hideForegroundApp() {
        detailsPopover?.performClose(nil)
        dashboardWindow?.orderOut(nil)
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    private func startDismissMonitors() {
        stopDismissMonitors()

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in
                self?.detailsPopover?.performClose(nil)
            }
        }

        localClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self,
                  self.detailsPopover?.isShown == true else {
                return event
            }

            let popoverWindow = self.detailsPopover?.contentViewController?.view.window
            let statusWindow = self.statusItem?.button?.window
            if event.window !== popoverWindow, event.window !== statusWindow {
                self.detailsPopover?.performClose(nil)
            }
            return event
        }
    }

    private func stopDismissMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localClickMonitor {
            NSEvent.removeMonitor(localClickMonitor)
            self.localClickMonitor = nil
        }
    }
}
