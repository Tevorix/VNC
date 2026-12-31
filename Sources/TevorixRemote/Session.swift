//
// Tevorix VNC
// Copyright (c) 2026 Tevorix Labs
// SPDX-License-Identifier: GPL-2.0-or-later
//
// See LICENSE for licensing details.
//

import SwiftUI
import AppKit
import VNCBridge

final class VNCSession: ObservableObject, Identifiable {
    enum Status: Equatable {
        case connecting, connected, disconnected, failed(String)
        var label: String {
            switch self {
            case .connecting: return "Connecting…"
            case .connected: return "Connected"
            case .disconnected: return "Disconnected"
            case .failed: return "Connection failed"
            }
        }
    }
    enum Command {
        case pointer(Int32, Int32, Int32)
        case key(UInt32, Bool)
        case clipboard(String)
    }
    let id = UUID()
    let device: Device
    @Published private(set) var status: Status = .connecting
    @Published private(set) var frame: CGImage?
    @Published private(set) var remoteClipboard: String?
    @Published var readOnly: Bool
    private let lock = NSLock()
    private var stopped = false
    private var commands: [Command] = []
    private var framePending = false
    private let worker = DispatchQueue(label: "com.tevorixlabs.remote.session", qos: .userInitiated)

    init(device: Device) {
        self.device = device
        self.readOnly = device.readOnly
    }
    func start(_ credential: Credential, didConnect: @escaping () -> Void) {
        negotiate(credential, allowLegacy: false, didConnect: didConnect)
    }
    private func negotiate(_ credential: Credential, allowLegacy: Bool, didConnect: @escaping () -> Void) {
        let key = "wayvnc.sha256.\(device.id.uuidString).\(device.host.lowercased()).\(device.port)"
        let pin = UserDefaults.standard.string(forKey: key) ?? (allowLegacy ? "ALLOW-LEGACY-ONCE" : "")
        worker.async { [self] in
            guard let session = tv_create() else { publish(.failed("Unable to allocate VNC session")); return }
            defer { tv_destroy(session) }
            guard !isStopped else { return }
            let ok = device.host.withCString { host in
                credential.username.withCString { user in
                    credential.password.withCString { password in
                        return pin.withCString { tv_connect(session, $0, host, Int32(device.port), user, password) }
                    }
                }
            }
            guard !isStopped else { return }
            guard ok != 0 else {
                let fingerprint = String(cString: tv_fingerprint(session))
                let message = String(cString: tv_error(session))
                if message == "LEGACY-VNC" && pin.isEmpty {
                    DispatchQueue.main.async { [weak self] in
                        guard let self, !self.isStopped else { return }
                        let prompt = NSAlert()
                        prompt.alertStyle = .warning
                        prompt.messageText = "Unencrypted VNC on \(self.device.host):\(self.device.port)"
                        prompt.informativeText = "This server offers traditional VNC password authentication. The desktop and keyboard traffic have no VNC encryption. Only continue over a trusted VPN or SSH tunnel with a dedicated VNC password. Only the first eight password bytes are used."
                        prompt.addButton(withTitle: "Cancel")
                        prompt.addButton(withTitle: "Connect Once")
                        guard prompt.runModal() == .alertSecondButtonReturn, !self.isStopped else {
                            self.publish(.failed("Traditional VNC cancelled.")); return
                        }
                        self.negotiate(credential, allowLegacy: true, didConnect: didConnect)
                    }
                } else if pin.isEmpty && !fingerprint.isEmpty {
                    DispatchQueue.main.async { [weak self] in
                        guard let self, !self.isStopped else { return }
                        let prompt = NSAlert()
                        prompt.messageText = "Verify \(self.device.host):\(self.device.port)"
                        prompt.informativeText = "Verify this SHA-256 \(message == "RSA-SPKI" ? "RSA public key (SPKI)" : "certificate") fingerprint using an independent trusted connection. Only continue if every pair matches.\n\n" + fingerprint + "\n\nYour password has not been sent."
                        prompt.addButton(withTitle: "Cancel")
                        prompt.addButton(withTitle: "Trust and Connect")
                        guard prompt.runModal() == .alertSecondButtonReturn, !self.isStopped else {
                            self.publish(.failed("Server identity not trusted. Reconnect to verify.")); return
                        }
                        UserDefaults.standard.set(fingerprint, forKey: key)
                        self.start(credential, didConnect: didConnect)
                    }
                } else {
                    self.publish(.failed(message.isEmpty ? "Check the host, port, credentials and authentication mode." : message))
                }
                return
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.isStopped else { return }
                self.status = .connected
                didConnect()
            }
            var needsFrame = true
            var lastFrame: TimeInterval = 0
            while !isStopped {
                var succeeded = true
                for command in takeCommands() {
                    switch command {
                    case let .pointer(x, y, mask): succeeded = tv_pointer(session, x, y, mask) != 0
                    case let .key(key, down): succeeded = tv_key(session, key, down ? 1 : 0) != 0
                    case let .clipboard(text):
                        let data = Array(text.utf8)
                        succeeded = data.withUnsafeBytes { raw in
                            if data.isEmpty { return true }
                            return tv_send_clipboard(session, raw.baseAddress?.assumingMemoryBound(to: CChar.self), Int32(data.count)) != 0
                        }
                    }
                    if !succeeded { break }
                }
                if !succeeded { publish(.failed("Remote input connection was lost.")); return }
                let result = tv_step(session)
                if result < 0 { publish(.failed("The VNC server closed the connection or stopped responding.")); return }
                if result > 0 { needsFrame = true }
                let now = ProcessInfo.processInfo.systemUptime
                if needsFrame, now - lastFrame >= 1.0 / 30.0, claimFrameSlot() {
                    needsFrame = false; lastFrame = now
                    let w = Int(tv_width(session)), h = Int(tv_height(session))
                    if w > 0, h > 0, let pixels = tv_pixels(session) {
                        let data = Data(bytes: pixels, count: w * h * 4)
                        let provider = CGDataProvider(data: data as CFData)
                        let image = provider.flatMap {
                            CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                    provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
                        }
                        DispatchQueue.main.async { [weak self] in
                            guard let self else { return }
                            if !self.isStopped { self.frame = image }
                            self.releaseFrameSlot()
                        }
                    } else { releaseFrameSlot() }
                }
                var length: Int32 = 0
                if let bytes = tv_clipboard(session, &length), length >= 0 {
                    let data = Data(bytes: bytes, count: Int(length))
                    let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
                    tv_clear_clipboard(session)
                    DispatchQueue.main.async { [weak self] in self?.remoteClipboard = text }
                }
            }
        }
    }
    private var isStopped: Bool { lock.lock(); defer { lock.unlock() }; return stopped }
    private func claimFrameSlot() -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard !framePending else { return false }; framePending = true; return true
    }
    private func releaseFrameSlot() { lock.lock(); framePending = false; lock.unlock() }
    private func takeCommands() -> [Command] {
        lock.lock(); defer { lock.unlock() }
        let items = commands; commands.removeAll(keepingCapacity: true); return items
    }
    func enqueue(_ command: Command, releasing: Bool = false) {
        guard (!readOnly || releasing), status == .connected else { return }
        lock.lock(); defer { lock.unlock() }
        guard !stopped else { return }
        // Compress consecutive mouse movements, preserving button transitions.
        if case let .pointer(_, _, mask) = command,
           case let .pointer(_, _, lastMask)? = commands.last, mask == lastMask {
            commands[commands.count - 1] = command
        } else { commands.append(command) }
    }
    func disconnect() {
        lock.lock(); stopped = true; commands.removeAll(); lock.unlock()
        status = .disconnected; frame = nil
    }
    private func publish(_ state: Status) {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isStopped else { return }
            self.status = state; self.frame = nil
        }
    }
}
