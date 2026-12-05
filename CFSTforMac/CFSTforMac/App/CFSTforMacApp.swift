import AppKit
import SwiftUI

@main
struct CFSTforMacApp: App {
    @State private var store = AppStore()

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView(store: store)
                .preferredColorScheme(store.settings.appearance.colorScheme)
                .environment(\.locale, store.resolvedLocale)
                .onAppear {
                    store.applyAppearance()
                }
        } label: {
            HStack(spacing: 4) {
                Image(nsImage: CFSTMenuBarIcon.templateImage(isRunning: store.isRunning))
                if store.isRunning, let status = store.menuBarCompactStatus {
                    Text(status)
                        .font(.caption.monospacedDigit())
                }
            }
        }
        .menuBarExtraStyle(.window)

        Window("CFSTforMac", id: "main") {
            MainWindowView(store: store)
                .frame(minWidth: 860, minHeight: 560)
                .preferredColorScheme(store.settings.appearance.colorScheme)
                .environment(\.locale, store.resolvedLocale)
                .onAppear {
                    store.applyAppearance()
                    store.refreshLaunchAtLoginStatus()
                }
        }
        .defaultSize(width: 980, height: 660)
    }
}
