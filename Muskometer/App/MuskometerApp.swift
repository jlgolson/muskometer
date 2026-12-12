import SwiftUI

#if DEBUG && MUSKOMETER_TEST_HOST
@main
struct MuskometerApp: App {
    static let isIsolatedTestHost = true

    var body: some Scene {
        Settings { EmptyView() }
    }
}
#else
@main
struct MuskometerApp: App {
    private let viewModel: GainsViewModel
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
        LaunchAtLoginManager.reconcile(with: AppSettings.shared)
        let settings = AppSettings.shared
        let updateCoordinator = UpdateCoordinator(settings: settings)
        let viewModel = GainsViewModel(settings: settings, updateCoordinator: updateCoordinator)
        self.viewModel = viewModel
        updateCoordinator.start()
        AppDelegate.onTerminateHandler = { @MainActor in
            viewModel.stop()
            updateCoordinator.stop()
        }
        AppDelegate.shareShortcutHandler = { @MainActor in
            viewModel.copyShareToPasteboard()
        }
        AppDelegate.menuBarDisplayModeCycleHandler = { @MainActor in
            settings.cycleMenuBarDisplayMode()
        }
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverContentView(viewModel: viewModel)
        } label: {
            MenuBarLabelView(viewModel: viewModel)
                .onChange(of: viewModel.settings.globalCopyShortcut) { _, enabled in
                    appDelegate.configureCopyShortcut(global: enabled)
                }
        }
        .menuBarExtraStyle(.window)
        .commands {
            CommandGroup(replacing: .appInfo) {
                OpenAboutWindowButton()
            }

            CommandGroup(after: .toolbar) {
                Button(viewModel.settings.shareFormat.buttonTitle) {
                    _ = viewModel.copyShareToPasteboard()
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(viewModel.snapshot == nil)

                Button("Refresh") {
                    Task { await viewModel.refresh(force: true) }
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(viewModel.isLoading)
            }

            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    viewModel.updateCoordinator.checkNow()
                }
            }

            CommandGroup(replacing: .appSettings) {
                OpenSettingsButton()
            }
        }

        Settings {
            SettingsView(settings: viewModel.settings, viewModel: viewModel)
        }
        // Never open Settings from widget / custom-scheme activation.
        .handlesExternalEvents(matching: [])

        Window("About Muskometer", id: "about") {
            AboutView(settings: viewModel.settings)
        }
        .windowResizability(.contentSize)
        // Widget taps use muskometer://… — without this empty match set, SwiftUI
        // opens the About window as the default external-event scene.
        .handlesExternalEvents(matching: [])
    }
}

#if DEBUG
extension MuskometerApp {
    static let isIsolatedTestHost = false
}
#endif
#endif
