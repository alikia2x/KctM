//
//  Config.swift
//  KctM
//
//  Created by alikia on 2026/1/12.
//

import Foundation
import SwiftData

import Foundation
import SwiftData

enum EncryptionMethod: String, Codable {
    case aes;
    case aes_128 = "aes-128";
    case aes_128_gcm = "aes-128-gcm";
    case aes_192 = "aes-192";
    case salsa20;
    case blowfish;
    case twofish;
    case cast5;
    case triple_des = "3des";
    case tea;
    case xtea;
    case xor;
    case sm4;
    case none;
}

enum ConnectionMode: String, Codable {
    case fast3;
    case fast2;
    case fast;
    case normal;
    case manual;
}

// MARK: - KCP Client Options
struct KCPClientOptions: Codable {
    var localAddr: String?
    var key: String?
    var crypt: EncryptionMethod?
    var mode: ConnectionMode?
    var qppEnabled: Bool?
    var qppCount: Int?
    var conn: Int?
    var mtu: Int?
    var sndWnd: Int?
    var rcvWnd: Int?
    var dataShard: Int?
    var parityShard: Int?
    var noComp: Bool?
    var tcp: Bool?

    static func defaultOptions() -> KCPClientOptions {
        return KCPClientOptions(
            localAddr: ":10022",
            key: "it's a secret",
            crypt: .aes,
            mode: .fast2,
            qppEnabled: false,
            qppCount: 61,
            conn: 1,
            mtu: 1350,
            sndWnd: 128,
            rcvWnd: 512,
            dataShard: 10,
            parityShard: 3,
            noComp: false,
            tcp: false
        )
    }

    func merged(with override: KCPClientOptions?) -> KCPClientOptions {
        guard let override = override else { return self }
        var base = self
        
        let mirror = Mirror(reflecting: override)
        for child in mirror.children {
            if let label = child.label,
               let value = child.value as? AnyOptional,
               !value.isNil {
                base[keyPath: label] = value
            }
        }
        return base
    }
    
    private subscript(keyPath label: String) -> Any? {
        get { nil }
        set {
            switch label {
            case "localAddr": self.localAddr = newValue as? String
            case "key": self.key = newValue as? String
            case "crypt": self.crypt = newValue as? EncryptionMethod
            case "mode": self.mode = newValue as? ConnectionMode
            case "qppEnabled": self.qppEnabled = newValue as? Bool
            case "qppCount": self.qppCount = newValue as? Int
            case "conn": self.conn = newValue as? Int
            case "mtu": self.mtu = newValue as? Int
            case "sndWnd": self.sndWnd = newValue as? Int
            case "rcvWnd": self.rcvWnd = newValue as? Int
            case "dataShard": self.dataShard = newValue as? Int
            case "parityShard": self.parityShard = newValue as? Int
            case "noComp": self.noComp = newValue as? Bool
            case "tcp": self.tcp = newValue as? Bool
            default: break
            }
        }
    }
}

protocol AnyOptional { var isNil: Bool { get } }
extension Optional: AnyOptional { var isNil: Bool { self == nil } }

// MARK: - App & Server Models
@Model
final class AppConfig {
    @Relationship(deleteRule: .cascade)
    var servers: [ServerConfig] = []
    
    var defaultConfig: KCPClientOptions

    init(servers: [ServerConfig] = [], defaultConfig: KCPClientOptions = .defaultOptions()) {
        self.servers = servers
        self.defaultConfig = defaultConfig
    }
}

@Model
final class ServerConfig {
    @Attribute(.unique) var id: UUID = UUID()
    var name: String
    var remoteAddress: String
    var enabled: Bool
    
    var overrides: KCPClientOptions?

    init(id: UUID = UUID(),name: String, remoteAddress: String, enabled: Bool = true, overrides: KCPClientOptions? = nil) {
        self.id = id
        self.name = name
        self.remoteAddress = remoteAddress
        self.enabled = enabled
        self.overrides = overrides
    }

    func resolve(against global: KCPClientOptions) -> KCPClientOptions {
        return global.merged(with: overrides)
    }
}

@MainActor
class ConfigHandler {
    static let shared = ConfigHandler()
    
    let container: ModelContainer
    let context: ModelContext

    private init() {
        let schema = Schema([AppConfig.self, ServerConfig.self])
        let config = ModelConfiguration(isStoredInMemoryOnly: false)
        
        do {
            container = try ModelContainer(for: schema, configurations: [config])
            context = container.mainContext
        } catch {
            fatalError("Failed to initialize SwiftData container: \(error)")
        }
    }

    func getAppConfig() -> AppConfig {
        let descriptor = FetchDescriptor<AppConfig>()
        
        do {
            let configs = try context.fetch(descriptor)
            if let firstConfig = configs.first {
                // delete redundant config records from DB
                if configs.count > 1 {
                    for i in 1..<configs.count {
                        context.delete(configs[i])
                    }
                    try? context.save()
                }
                return firstConfig
            } else {
                // DB is empty
                let newConfig = AppConfig()
                context.insert(newConfig)
                try? context.save()
                return newConfig
            }
        } catch {
            return AppConfig()
        }
    }
    
    func save() {
        if context.hasChanges {
            try? context.save()
        }
    }
    
    func addServer(to config: AppConfig) -> ServerConfig {
        let server = ServerConfig(name: "New Server", remoteAddress: "127.0.0.1:29900")
        config.servers.append(server)
        save()
        return server
    }

    func deleteServer(_ server: ServerConfig, from config: AppConfig) {
        config.servers.removeAll { $0.id == server.id }
        context.delete(server)
        save()
    }
}
