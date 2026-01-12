//
//  Process.swift
//  KctM
//
//  Created by alikia on 2026/1/18.
//

import Foundation
import SwiftData
import OSLog

enum ProcessStatus: Equatable {
    case stopped
    case running(pid: Int32)
    case starting
    case error(String)
    
    // Manual equatable implementation for associated values
    static func == (lhs: ProcessStatus, rhs: ProcessStatus) -> Bool {
        switch (lhs, rhs) {
        case (.stopped, .stopped):
            return true
        case (.running(let lhsPid), .running(let rhsPid)):
            return lhsPid == rhsPid
        case (.starting, .starting):
            return true
        case (.error(let lhsMsg), .error(let rhsMsg)):
            return lhsMsg == rhsMsg
        default:
            return false
        }
    }
}

struct KCPInstance: Identifiable {
    let id: UUID
    var status: ProcessStatus = .stopped
}

private func ensureExecutable(url: URL) {
    let path = url.path
    var attributes = try? FileManager.default.attributesOfItem(atPath: path)
    if let permissions = attributes?[.posixPermissions] as? NSNumber {
        let p = permissions.uint16Value
        // If not executable (0o755), set it
        if p != 0o755 {
            attributes?[.posixPermissions] = 0o755
            try? FileManager.default.setAttributes(attributes!, ofItemAtPath: path)
        }
    }
}

@Observable
@MainActor
class KCPManager {
    static let shared = KCPManager()
    
    // Tracks UI-relevant state for each server
    var instanceStatuses: [UUID: ProcessStatus] = [:]
    
    // Internal storage for running NSTasks
    private var activeProcesses: [UUID: Process] = [:]
    private var activeTmpURLs: [UUID: URL] = [:]
    var instanceLogs: [UUID: String] = [:]
    private let maxLogLength = 50000
    private let logger = Logger(subsystem: "com.alikia.KctM", category: "KCPManager")

    private init() {}
    
    func isRunning(_ serverID: UUID) -> Bool {
        if let status = instanceStatuses[serverID] {
            if case .running = status { return true }
        }
        return false
    }
    
    func clearLogs(for serverID: UUID) {
        instanceLogs[serverID] = ""
    }
    
    func getStatus(server: ServerConfig) -> String {
        guard let status = instanceStatuses[server.id] else {
            return "nonexistent"
        }
        switch status {
        case .stopped:
            return "stopped"
        case .starting:
            return "starting"
        case .running(let pid):
            return "running (PID: \(pid))"
        case .error(let msg):
            return "error: \(msg.prefix(100))"
        }
    }
    
    func getRawStatus(server: ServerConfig) -> ProcessStatus? {
        return instanceStatuses[server.id]
    }

    /// Starts a KCP process for a specific server configuration
    func start(server: ServerConfig, globalOptions: KCPClientOptions) {
        let id = server.id
        if isRunning(id) { return }
        
        instanceStatuses[id] = .starting
        instanceLogs[id] = (instanceLogs[id] ?? "") + "\n--- Starting Session ---\n"

        guard let bundleBinaryURL = Bundle.main.url(forResource: "kcptun-client", withExtension: nil) else {
            let msg = "Error: kcptun-client binary not found in bundle."
            instanceStatuses[id] = .error(msg)
            return
        }
        
        let process = Process()
        let outputPipe = Pipe()
        let inputPipe = Pipe()
        process.standardInput = inputPipe
        process.standardOutput = outputPipe
        process.standardError = outputPipe // Merge stdout and stderr
        setupLogHandler(for: outputPipe, serverID: id)
        
        let finalOptions = server.resolve(against: globalOptions)
        process.arguments = buildArguments(remote: server.remoteAddress, options: finalOptions)
        process.executableURL = bundleBinaryURL
        
        process.terminationHandler = { [id] _ in
            Task { @MainActor in
                KCPManager.shared.instanceStatuses[id] = .stopped
                KCPManager.shared.activeProcesses.removeValue(forKey: id)
            }
        }

        do {
            try process.run()
            instanceStatuses[id] = .running(pid: process.processIdentifier)
            activeProcesses[id] = process
        } catch {
            instanceStatuses[id] = .error(error.localizedDescription)
        }
    }
    
    private func setupLogHandler(for pipe: Pipe, serverID: UUID) {
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            if let output = String(data: data, encoding: .utf8) {
                Task { @MainActor in
                    let current = self.instanceLogs[serverID] ?? ""
                    var newLogs = current + output
                    if newLogs.count > self.maxLogLength {
                        newLogs = String(newLogs.suffix(self.maxLogLength))
                    }
                    self.instanceLogs[serverID] = newLogs
                }
            }
        }
    }

    /// Stops a running KCP process
    func stop(serverID: UUID) {
        if let process = activeProcesses[serverID], process.isRunning {
            process.terminate()
        }
    }
    
    /// Stops all active processes (useful on App Quit)
    func stopAll() {
        for id in activeProcesses.keys {
            stop(serverID: id)
        }
    }

    /// Converts KCPClientOptions struct into CLI flags
    private func buildArguments(remote: String, options: KCPClientOptions) -> [String] {
        var args: [String] = []
        if let local = options.localAddr {
            if !local.contains(":"), let port = Int(local), (0...65535).contains(port) {
                args += ["-l", ":\(local)"]
            } else {
                args += ["-l", local]
            }
        }
        args += ["-r", remote]
        if let key = options.key { args += ["--key", key] }
        if let crypt = options.crypt?.rawValue { args += ["--crypt", crypt] }
        if let mode = options.mode?.rawValue { args += ["--mode", mode] }
        if let mtu = options.mtu { args += ["--mtu", "\(mtu)"] }
        if let snd = options.sndWnd { args += ["--sndwnd", "\(snd)"] }
        if let rcv = options.rcvWnd { args += ["--rcvwnd", "\(rcv)"] }
        if let ds = options.dataShard, let ps = options.parityShard {
            args += ["--datashard", "\(ds)", "--parityshard", "\(ps)"]
        }
        if let conn = options.conn { args += ["--conn", "\(conn)"] }
        if options.noComp == true { args += ["--nocomp"] }
        if options.tcp == true { args += ["--tcp"] }
        return args
            
    }
}
