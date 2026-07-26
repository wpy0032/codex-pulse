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
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item

        guard let button = item.button else { return }
        button.image = progressImage(usedPercent: 0)
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .bold)
        button.title = "…"
        button.toolTip = "Codex Pulse 正在读取"
        button.target = self
        button.action = #selector(statusItemClicked)

        Publishers.CombineLatest4(
            store.$snapshot,
            store.$errorMessage,
            store.$isRefreshing,
            store.$lastSyncedAt
        )
            .receive(on: RunLoop.main)
            .sink { [weak self] snapshot, error, isRefreshing, lastSyncedAt in
                self?.updateStatusItem(
                    snapshot: snapshot,
                    error: error,
                    isRefreshing: isRefreshing,
                    lastSyncedAt: lastSyncedAt
                )
            }
            .store(in: &cancellables)
    }

    private func installDashboardWindow(store: UsageStore) {
        let content = NSHostingController(rootView: UsageView(store: store))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 430, height: 430),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Codex Pulse"
        window.isOpaque = false
        window.backgroundColor = .clear
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 430, height: 430)
        window.contentViewController = content
        window.isReleasedWhenClosed = false
        window.center()
        dashboardWindow = window
    }

    private func installDetailsPopover(store: UsageStore) {
        let popover = NSPopover()
        popover.contentSize = NSSize(width: 430, height: 430)
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentViewController = NSHostingController(rootView: UsageView(store: store))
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

    private func updateStatusItem(
        snapshot: UsageSnapshot?,
        error: String?,
        isRefreshing: Bool,
        lastSyncedAt: Date?
    ) {
        guard let button = statusItem?.button else { return }
        if let snapshot {
            let percent = snapshot.mostUsedPercent.formatted(
                .number.precision(.fractionLength(0))
            )
            button.image = progressImage(usedPercent: snapshot.mostUsedPercent)
            button.title = "\(percent)%"
            let syncText = lastSyncedAt.map {
                "，同步于 \($0.formatted(.relative(presentation: .named)))"
            } ?? ""
            button.toolTip = isRefreshing
                ? "Codex Pulse：正在同步"
                : "Codex Pulse：已用 \(percent)%\(syncText)"
        } else if error != nil {
            button.image = NSImage(
                systemSymbolName: "exclamationmark.circle",
                accessibilityDescription: "Codex Pulse 读取失败"
            )
            button.title = "—"
            button.toolTip = isRefreshing
                ? "Codex Pulse：正在同步"
                : "Codex Pulse 暂不可用，点击查看详情"
        } else {
            button.image = progressImage(usedPercent: 0)
            button.title = "…"
            button.toolTip = "Codex Pulse 正在读取"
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
            let radius: CGFloat = 6.25

            let track = NSBezierPath()
            track.appendArc(
                withCenter: center,
                radius: radius,
                startAngle: 0,
                endAngle: 360
            )
            track.lineWidth = 3.1
            NSColor.labelColor.withAlphaComponent(0.48).setStroke()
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
                progress.lineWidth = 3.2
                progress.lineCapStyle = .round

                // A contrasting under-stroke keeps the colored progress visible
                // on both light and dark/translucent menu bars.
                progress.lineWidth = 4.6
                NSColor.windowBackgroundColor.withAlphaComponent(0.95).setStroke()
                progress.stroke()

                progress.lineWidth = 3.2
                tint.setStroke()
                progress.stroke()
            }

            let dotRect = NSRect(
                x: center.x - 1.5,
                y: center.y - 1.5,
                width: 3,
                height: 3
            )
            tint.setFill()
            NSBezierPath(ovalIn: dotRect).fill()
            return true
        }
        image.accessibilityDescription = "Codex 已用 \(Int(clamped.rounded()))%"
        image.isTemplate = false
        return image
    }

    @objc private func statusItemClicked() {
        guard let button = statusItem?.button,
              let popover = detailsPopover else { return }

        if popover.isShown {
            popover.performClose(nil)
        } else {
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
