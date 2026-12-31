//
// Tevorix VNC
// Copyright (c) 2026 Tevorix Labs
// SPDX-License-Identifier: GPL-2.0-or-later
//
// See LICENSE for licensing details.
//

import Combine
import Foundation
import Security

struct Device: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""
    var host = ""
    var port = 5900
    var group = ""
    var favorite = false
    var remember = true
    var readOnly = false
    var wayVNC: Bool?
    var lastConnected: Date?
}
struct Credential: Codable {
    var username = ""
    var password = ""
}
enum Keychain {
    private static let service = "com.tevorixlabs.remote.credentials"
    static func query(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service, kSecAttrAccount as String: id.uuidString]
    }
    static func read(_ id: UUID) throws -> Credential? {
        var q = query(id); q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else { throw Failure(status) }
        return try JSONDecoder().decode(Credential.self, from: data)
    }
    static func write(_ credential: Credential, for id: UUID) throws {
        let data = try JSONEncoder().encode(credential)
        let q = query(id)
        let attrs = [kSecValueData as String: data]
        let status = SecItemUpdate(q as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound {
            var add = q; add[kSecValueData as String] = data
            let addStatus = SecItemAdd(add as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw Failure(addStatus) }
        } else if status != errSecSuccess { throw Failure(status) }
    }
    static func remove(_ id: UUID) throws {
        let status = SecItemDelete(query(id) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure(status) }
    }
    struct Failure: LocalizedError {
        let status: OSStatus
        init(_ status: OSStatus) { self.status = status }
        var errorDescription: String? { "Keychain: \(SecCopyErrorMessageString(status, nil) as String? ?? String(status))" }
    }
}
final class DeviceStore: ObservableObject {
    @Published private(set) var devices: [Device] = []
    @Published var error: String?
    private let file: URL
    init() {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Tevorix Remote", isDirectory: true)
        file = root.appendingPathComponent("devices.json")
        if FileManager.default.fileExists(atPath: file.path) {
            do { devices = try JSONDecoder().decode([Device].self, from: Data(contentsOf: file)) }
            catch { self.error = "Could not load devices: \(error.localizedDescription)" }
        }
    }
    private func commit(_ next: [Device]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(next).write(to: file, options: .atomic)
        devices = next
    }
    func save(_ device: Device, credential: Credential) throws {
        let old = try Keychain.read(device.id)
        if device.remember { try Keychain.write(credential, for: device.id) }
        else { try Keychain.remove(device.id) }
        var next = devices
        if let i = next.firstIndex(where: { $0.id == device.id }) { next[i] = device } else { next.append(device) }
        do { try commit(next) } catch {
            if let old { try? Keychain.write(old, for: device.id) } else { try? Keychain.remove(device.id) }
            throw error
        }
    }
    func remove(_ device: Device) throws {
        let old = try Keychain.read(device.id)
        try Keychain.remove(device.id)
        do { try commit(devices.filter { $0.id != device.id }) } catch {
            if let old { try? Keychain.write(old, for: device.id) }
            throw error
        }
    }
    func connected(_ id: UUID) {
        var next = devices
        guard let i = next.firstIndex(where: { $0.id == id }) else { return }
        next[i].lastConnected = Date()
        do { try commit(next) } catch { self.error = error.localizedDescription }
    }
    func toggleFavorite(_ id: UUID) {
        var next = devices
        guard let i = next.firstIndex(where: { $0.id == id }) else { return }
        next[i].favorite.toggle()
        do { try commit(next) } catch { self.error = error.localizedDescription }
    }
}
