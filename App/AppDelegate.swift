import AppKit
import Combine
import CursorDuckerCore
import SwiftUI

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    public let controller = AppController()

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var settingsWindow: NSWindow?
    private let settingsNavState = SettingsNavigationState()
    private var cancellables = Set<AnyCancellable>()

    // Milestone 2, 3, and 4 modules
    public private(set) var spotlightController: SpotlightController?
    public private(set) var magnificationController: MagnificationController?
    public private(set) var annotationController: AnnotationSessionController?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        applyActivationPolicy(for: controller.settings.preferences)
        setupMenuBarItem()
        wireControllerActions()
        setupExpansionModules()

        controller.$activeFlags
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] flags in
                self?.updateStatusItemAppearance(active: flags.isAnyOverlayEnabled)
            }
            .store(in: &cancellables)
    }

    public func applicationWillTerminate(_ notification: Notification) {
        magnificationController?.stopCapture()
        controller.disableAllOverlays()
        controller.flushPendingSettingsSave()
        controller.hotKeyManager.unregisterAll()
        controller.pointerMonitor.stop()
        controller.modifierGestureMonitor.setEnabled(false)
        controller.refreshDriver.stop()
    }

    public func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        let toggleHalo = NSMenuItem(
            title: controller.isHighlighterEnabled ? "Disable Pointer Highlighter" : "Enable Pointer Highlighter",
            action: #selector(menuToggleHighlighter),
            keyEquivalent: ""
        )
        toggleHalo.target = self
        menu.addItem(toggleHalo)

        let toggleSpot = NSMenuItem(
            title: controller.isSpotlightEnabled ? "Disable Spotlight" : "Enable Spotlight",
            action: #selector(menuToggleSpotlight),
            keyEquivalent: ""
        )
        toggleSpot.target = self
        menu.addItem(toggleSpot)

        let toggleAnnot = NSMenuItem(
            title: controller.isAnnotationEnabled ? "Stop Annotation" : "Start Annotation",
            action: #selector(menuToggleAnnotation),
            keyEquivalent: ""
        )
        toggleAnnot.target = self
        menu.addItem(toggleAnnot)

        menu.addItem(.separator())

        let openSettings = NSMenuItem(
            title: "Settings…",
            action: #selector(menuOpenSettings),
            keyEquivalent: ","
        )
        openSettings.target = self
        menu.addItem(openSettings)
        return menu
    }

    public func openSettingsWindow(initialTab: SettingsTab = .pointer) {
        popover?.performClose(nil)
        settingsNavState.selectedTab = initialTab

        if let existing = settingsWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = SettingsView(
            controller: controller,
            navState: settingsNavState,
            onChooseScreenshotFolder: { [weak self] in
                self?.chooseScreenshotFolder()
            }
        )
        let hosting = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: hosting)
        window.title = "CursorDucker Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.center()
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow = window
    }

    private func setupMenuBarItem() {
        guard controller.settings.preferences.showMenuBarIcon else {
            if let existing = statusItem {
                NSStatusBar.system.removeStatusItem(existing)
                statusItem = nil
            }
            return
        }

        if statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            if let button = item.button {
                button.action = #selector(togglePopover(_:))
                button.target = self
                button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            }
            statusItem = item
        }

        let pop = NSPopover()
        pop.behavior = .transient
        pop.contentViewController = NSHostingController(rootView: MenuBarPopoverView(controller: controller))
        popover = pop

        updateStatusItemAppearance(active: controller.snapshot.isAnyOverlayEnabled)
    }

    private func updateStatusItemAppearance(active: Bool) {
        guard let button = statusItem?.button else { return }
        let symbolName = active ? "cursorarrow.click.2" : "cursorarrow.rays"
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: active ? .bold : .regular)
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "CursorDucker")?
            .withSymbolConfiguration(config)
        image?.isTemplate = !active
        button.image = image
        button.contentTintColor = active ? .controlAccentColor : nil
        button.toolTip = active ? "CursorDucker (Active)" : "CursorDucker"
    }

    private func wireControllerActions() {
        controller.onOpenSettings = { [weak self] in
            self?.openSettingsWindow(initialTab: .pointer)
        }
        controller.onOpenSharingGuide = { [weak self] in
            self?.openSettingsWindow(initialTab: .sharing)
        }
        controller.onAppIconVisibilityChanged = { [weak self] prefs in
            self?.applyActivationPolicy(for: prefs)
            self?.setupMenuBarItem()
        }
    }

    private func setupExpansionModules() {
        let coordinator = controller.overlayCoordinator
        let spotlight = SpotlightController(coordinator: coordinator)
        let permissions = PermissionManager()
        let captureService = ScreenCaptureService()
        let magnification = MagnificationController(
            coordinator: coordinator,
            permissionManager: permissions,
            captureService: captureService
        )
        let exporter = ScreenshotExporter(
            captureService: captureService,
            permissionManager: permissions
        )
        let annotation = AnnotationSessionController(
            appController: controller,
            coordinator: coordinator,
            exporter: exporter
        )

        self.spotlightController = spotlight
        self.magnificationController = magnification
        self.annotationController = annotation

        // Ensure newly connected monitors get all overlay views attached immediately.
        coordinator.onSlotCreated = { [weak spotlight, weak magnification, weak annotation] slot in
            spotlight?.attach(to: slot)
            magnification?.attach(to: slot)
            annotation?.attach(to: slot)
        }

        magnification.onPermissionDenied = { [weak self] in
            self?.controller.setMagnificationEnabled(false)
            self?.controller.showTemporaryStatus("Enable Screen Recording permission for Magnification.")
        }

        controller.onToggleMagnificationHook = { [weak self, weak magnification] enabled in
            let activeID = self?.controller.snapshot.activeDisplayID
            magnification?.setEnabled(enabled, activeDisplayID: activeID)
        }

        controller.onToggleAnnotationHook = { [weak self, weak annotation] enabled in
            if enabled {
                self?.popover?.performClose(nil)
            }
            let activeID = self?.controller.snapshot.activeDisplayID
            annotation?.setAnnotationEnabled(enabled, preferredDisplayID: activeID)
        }

        controller.onToggleWhiteboardHook = { [weak self, weak annotation] enabled in
            guard let self else { return }
            if enabled {
                self.popover?.performClose(nil)
            }
            annotation?.syncSettings(self.controller.settings, snapshot: self.controller.snapshot)
        }

        controller.onCaptureScreenshotHook = { [weak annotation] copyToClipboard in
            annotation?.exportScreenshot(copyToClipboard: copyToClipboard)
        }

        controller.onRenderMotionLayers = { [weak spotlight, weak magnification] snapshot, settings in
            spotlight?.render(snapshot: snapshot, settings: settings.spotlight)
            magnification?.render(snapshot: snapshot, settings: settings.magnification)
        }

        controller.onSyncSettingsOrToggle = { [weak annotation] snapshot, settings in
            annotation?.syncSettings(settings, snapshot: snapshot)
        }
    }

    private func applyActivationPolicy(for prefs: AppPreferences) {
        NSApp.setActivationPolicy(prefs.showDockIcon ? .regular : .accessory)
    }

    private func chooseScreenshotFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose Folder"
        panel.message = "Select default folder for saving annotated screenshots."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let bookmark = try url.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            controller.updateSettings {
                $0.preferences.screenshotFolderBookmark = bookmark
                $0.preferences.screenshotFolderDisplayPath = url.path
            }
        } catch {
            controller.showTemporaryStatus("Could not save folder bookmark.")
        }
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button, let popover else { return }
        if NSApp.currentEvent?.type == .rightMouseUp {
            controller.toggleHighlighter()
            return
        }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    @objc private func menuToggleHighlighter() { controller.toggleHighlighter() }
    @objc private func menuToggleSpotlight() { controller.toggleSpotlight() }
    @objc private func menuToggleAnnotation() { controller.toggleAnnotation() }
    @objc private func menuOpenSettings() { openSettingsWindow() }
}
