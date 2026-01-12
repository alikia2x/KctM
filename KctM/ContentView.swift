//
//  ContentView.swift
//  KctM
//
//  Created by alikia on 2026/1/12.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @Bindable var appConfig: AppConfig
    @State private var selection: ServerConfig?

    var body: some View {
        ZStack {
            NavigationSplitView(columnVisibility: $columnVisibility) {
                serverList
                    .navigationSplitViewColumnWidth(min: 150, ideal: 180, max: 220)
            } detail: {
                serverDetail
            }
        }
    }
}


// MARK: - Sidebar List
extension ContentView {
    private var serverList: some View {
        List(selection: $selection) {
            ForEach(appConfig.servers) { server in
                HStack {
                    Text(server.name)
                        .font(.headline)
                        .foregroundStyle(server.enabled ? .primary : .quaternary)
                }
                .tag(server)
                .contextMenu {
                    Button {
                        server.enabled.toggle()
                        ConfigHandler.shared.save()
                    } label: {
                        Label(server.enabled ? "Disable" : "Enable", systemImage: server.enabled ? "stop.fill" : "play")
                    }
                    Button(role: .destructive) {
                        deleteServer(server)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        }
        .navigationTitle("Servers")
        
    }

    private func deleteServer(_ server: ServerConfig) {
        if selection == server { selection = nil }
        ConfigHandler.shared.deleteServer(server, from: appConfig)
    }
}

// MARK: - Detail View
extension ContentView {
    private var serverDetail: some View {
        Group {
            if let selectedServer = selection {
                DetailEditor(server: selectedServer, globalDefault: appConfig.defaultConfig)
            } else {
                ContentUnavailableView(
                    "No Server Selected",
                    systemImage: "server.rack",
                    description: Text("Select or add a server from the sidebar")
                )
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    selection = nil
                } label: {
                    Label("Settings", systemImage: "gear")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    createNewServer()
                } label: {
                    Label("Add Server", systemImage: "plus")
                }
            }
        }
    }
    
    private func createNewServer() {
        let newServer = ConfigHandler.shared.addServer(to: appConfig)
        selection = newServer
    }
}

struct PropertyOverrideRow: View {
    let label: String
    let placeholder: String
    @Binding var text: String

    var body: some View {
        TextField(label, text: $text, prompt: Text(placeholder))
    }
}


// MARK: - Preview
#Preview {
    let schema = Schema([
        AppConfig.self,
        ServerConfig.self,
    ])
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: schema, configurations: config)

    let context = container.mainContext
    
    let appConfig = AppConfig()
    appConfig.defaultConfig.key = "global-secret-key"
    appConfig.defaultConfig.mtu = 1400
    
    let server1 = ServerConfig(
        name: "Server 1",
        remoteAddress: "8.8.8.8:29900"
    )
    
    var customOptions = KCPClientOptions()
    customOptions.key = "another-key"
    customOptions.mode = .fast2
    
    let server2 = ServerConfig(
        name: "Server 2",
        remoteAddress: "1.1.1.1:29900",
        overrides: customOptions
    )
    
    appConfig.servers.append(server1)
    appConfig.servers.append(server2)
    context.insert(appConfig)

    return ContentView(appConfig: appConfig)
        .modelContainer(container)
}
