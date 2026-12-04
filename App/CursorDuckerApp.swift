import AppKit
import SwiftUI

@main
struct CursorDuckerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            SettingsView(controller: appDelegate.controller)
        }
    }
}
