//
//  KctMApp.swift
//  KctM
//
//  Created by alikia on 2026/1/12.
//

import SwiftUI
import SwiftData

@main
struct KctMApp: App {
    let handler = ConfigHandler.shared
    
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        MenuBarExtra("KctM Control", systemImage: "bolt.fill") {
            Button("Settings") {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "settings")
                if let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "settings" }) {
                    window.orderFrontRegardless()
                    window.makeKey()
                }
            }

            Divider()

            Button("Exit") {
                NSApplication.shared.terminate(nil)
            }
        }
        
        Window("Settings", id: "settings") {
            RootContainerView()
                .frame(maxWidth: 900, maxHeight: 600)
                .modelContainer(handler.container)
        }
        .windowResizability(.contentSize)
    }
}


// MARK: - Root Container
struct RootContainerView: View {
    @Query private var configs: [AppConfig]
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Group {
            if let config = configs.first {
                HStack {
                    ContentView(appConfig: config)
                }
            } else {
                ProgressView("Initializing...")
            }
        }
        .onAppear(perform: ensureConfigExists)
    }

    private func ensureConfigExists() {
        if configs.isEmpty {
            let newConfig = AppConfig()
            modelContext.insert(newConfig)
            try? modelContext.save()
        }
    }
}
