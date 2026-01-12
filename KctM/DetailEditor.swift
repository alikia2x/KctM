//
//  DetailEditor.swift
//  KctM
//
//  Created by alikia on 2026/1/18.
//

import SwiftData
import SwiftUI

struct DetailEditor: View {
    @Bindable var server: ServerConfig
    let globalDefault: KCPClientOptions
    @State private var manager = KCPManager.shared

    var body: some View {
        Form {
            // 1. Terminal / Control Section
            Section("Status & Logs") {
                VStack(spacing: 12) {
                    controlPanel
                    logConsole
                }
                .padding(.vertical, 4)
            }

            // 2. Basic Connection
            Section("Connection") {
                TextField("Server Name", text: $server.name)
                TextField("Remote Address (Host:Port)", text: $server.remoteAddress)
                PropertyOverrideRow(label: "Local Listen Address", placeholder: globalDefault.localAddr ?? "", text: binding(for: \.localAddr))
            }

            // 3. Security
            Section("Security") {
                PropertyOverrideRow(label: "Password (Key)", placeholder: globalDefault.key ?? "", text: binding(for: \.key))
                Picker("Encryption", selection: binding(for: \.crypt, default: .aes)) {
                    ForEach([EncryptionMethod.aes, .aes_128, .aes_128_gcm, .salsa20, .none], id: \.self) { method in
                        Text(method.rawValue.uppercased()).tag(method)
                    }
                }
            }

            // 4. Performance & Protocol
            Section("Protocol Tuning") {
                Picker("Connection Mode", selection: binding(for: \.mode, default: .fast2)) {
                    Text("Fast 3").tag(ConnectionMode.fast3)
                    Text("Fast 2").tag(ConnectionMode.fast2)
                    Text("Fast").tag(ConnectionMode.fast)
                    Text("Normal").tag(ConnectionMode.normal)
                }
                
                HStack {
                    TextField("MTU", value: binding(for: \.mtu), format: .number.grouping(.never), prompt: Text(String(globalDefault.mtu ?? 1500)))
                }
                
                Toggle("Compression", isOn: Binding(
                    get: { !(binding(for: \.noComp, default: false).wrappedValue) },
                    set: { newValue in
                        binding(for: \.noComp, default: false).wrappedValue = !newValue
                    }
                ))
                Toggle("TCP Mode", isOn: binding(for: \.tcp, default: false))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Subcomponents
    
    private var controlPanel: some View {
        HStack {
            StatusBadge(status: manager.instanceStatuses[server.id] ?? .stopped)
            Spacer()
            if manager.isRunning(server.id) {
                Button(action: { manager.stop(serverID: server.id) }) {
                    Label("Stop Server", systemImage: "stop.fill")
                        .foregroundColor(.red)
                }
            } else {
                Button(action: { manager.start(server: server, globalOptions: globalDefault) }) {
                    Label("Start Server", systemImage: "play.fill")
                        .foregroundColor(.green)
                }
            }
            Button(action: { manager.clearLogs(for: server.id) }) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
        }
    }

    private var logConsole: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Text(manager.instanceLogs[server.id] ?? "Waiting for logs...")
                    .font(.system(.caption2, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .id("logEnd")
            }
            .frame(height: 180)
            .background(Color(NSColor.textBackgroundColor))
            .cornerRadius(6)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.2), lineWidth: 1))
            .onChange(of: manager.instanceLogs[server.id]) {
                proxy.scrollTo("logEnd", anchor: .bottom)
            }
        }
    }
}

// MARK: - Helper Views & Bindings
extension DetailEditor {
    
    // Generic binding creator for optional KCPClientOptions properties
    private func binding<T>(for keyPath: WritableKeyPath<KCPClientOptions, T?>, default defaultValue: T? = nil) -> Binding<T> where T: Equatable {
        Binding(
            get: {
                if let val = server.overrides?[keyPath: keyPath] { return val }
                return defaultValue! // Note: In production, ensure defaults match enum types
            },
            set: { newValue in
                if server.overrides == nil { server.overrides = KCPClientOptions() }
                server.overrides?[keyPath: keyPath] = newValue
            }
        )
    }
    
    // Specialized binding for String to handle placeholders/nil
    private func binding(for keyPath: WritableKeyPath<KCPClientOptions, String?>) -> Binding<String> {
        Binding(
            get: { server.overrides?[keyPath: keyPath] ?? "" },
            set: { newValue in
                if server.overrides == nil { server.overrides = KCPClientOptions() }
                server.overrides?[keyPath: keyPath] = newValue.isEmpty ? nil : newValue
            }
        )
    }

    private func binding(for keyPath: WritableKeyPath<KCPClientOptions, Int?>) -> Binding<Int?> {
        Binding(
            get: { server.overrides?[keyPath: keyPath] },
            set: { newValue in
                if server.overrides == nil { server.overrides = KCPClientOptions() }
                server.overrides?[keyPath: keyPath] = newValue
            }
        )
    }
}


struct StatusBadge: View {
    let status: ProcessStatus
    
    var body: some View {
        HStack(spacing: 6) {
            switch status {
            case .running(let pid):
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("Running (PID: \(pid))").bold()
            case .starting:
                ProgressView().controlSize(.small).padding(.trailing, 4)
                Text("Starting...")
            case .error(let msg):
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                Text("Error").toolTip(msg)
            case .stopped:
                Image(systemName: "nosign").foregroundStyle(.secondary)
                Text("Stopped")
            }
        }
        .font(.subheadline)
    }
}

extension View {
    func toolTip(_ text: String) -> some View {
        self.help(text)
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
