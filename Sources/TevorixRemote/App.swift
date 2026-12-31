//
// Tevorix VNC
// Copyright (c) 2026 Tevorix Labs
// SPDX-License-Identifier: GPL-2.0-or-later
//
// See LICENSE for licensing details.
//

import SwiftUI
import AppKit

@main
struct TevorixRemoteApp: App {
    @StateObject private var store = DeviceStore()
    @AppStorage("appearance") private var appearance = "System"
    init() { Brand.loadFonts() }
    var body: some Scene {
        WindowGroup("Tevorix VNC") {
            Workspace(store: store)
                .preferredColorScheme(appearance == "Dark" ? .dark : appearance == "Light" ? .light : nil)
                .frame(minWidth: 900, minHeight: 580)
        }
        .defaultSize(width: 1240, height: 780)
        Settings {
            Form {
                Picker("Appearance", selection: $appearance) {
                    ForEach(["System", "Light", "Dark"], id: \.self) { Text($0) }
                }
                LabeledContent("Storage", value: "This Mac")
                LabeledContent("Credentials", value: "macOS Keychain")
                Text("Use LAN or Tailscale. Never expose VNC directly to the internet.")
                    .foregroundStyle(.secondary)
            }.padding(24).frame(width: 430)
        }
    }
}

private enum Section: Hashable {
    case all, favorites, recent, group(String)
    var title: String {
        switch self {
        case .all: return "All devices"
        case .favorites: return "Favorites"
        case .recent: return "Recently accessed"
        case .group(let name): return name
        }
    }
}
private struct EditorRequest: Identifiable {
    let id = UUID()
    var device: Device
    var credential: Credential
    var isNew: Bool
}
private struct CredentialRequest: Identifiable {
    let id = UUID()
    var device: Device
}
struct Workspace: View {
    @ObservedObject var store: DeviceStore
    @Environment(\.colorScheme) private var scheme
    private var brand: Brand { Brand(dark: scheme == .dark) }
    @State private var section: Section = .all
    @State private var search = ""
    @State private var sessions: [VNCSession] = []
    @State private var selectedSession: UUID?
    @State private var editor: EditorRequest?
    @State private var credentials: CredentialRequest?
    @State private var pendingDelete: Device?
    @State private var error: String?
    private var groups: [String] { Array(Set(store.devices.map(\.group).filter { !$0.isEmpty })).sorted() }
    private var filtered: [Device] {
        var items = store.devices
        switch section {
        case .all: break
        case .favorites: items = items.filter(\.favorite)
        case .recent: items = items.filter { $0.lastConnected != nil }
        case .group(let name): items = items.filter { $0.group == name }
        }
        if !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            items = items.filter { "\($0.name) \($0.host) \($0.group)".localizedCaseInsensitiveContains(search) }
        }
        if section == .recent {
            return items.sorted { ($0.lastConnected ?? .distantPast) > ($1.lastConnected ?? .distantPast) }
        }
        return items.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 224)
            Rectangle().fill(brand.border).frame(width: 1)
            VStack(spacing: 0) {
                tabs
                if let id = selectedSession, let session = sessions.first(where: { $0.id == id }) {
                    SessionPane(session: session, brand: brand, reconnect: { reconnect(session) }, disconnect: { close(session) })
                        .id(session.id)
                } else { deviceList }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(brand.text).background(brand.bg)
        .font(Brand.body())
        .sheet(item: $editor) { request in
            DeviceEditor(device: request.device, credential: request.credential, isNew: request.isNew) { device, credential in
                try store.save(device, credential: credential)
                editor = nil
            }
        }
        .sheet(item: $credentials) { request in
            CredentialPrompt(device: request.device) { credential, remember in
                if remember {
                    var updated = request.device; updated.remember = true
                    try store.save(updated, credential: credential)
                    start(updated, credential)
                } else { start(request.device, credential) }
                credentials = nil
            }
        }
        .alert("Delete device?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("Cancel", role: .cancel) { pendingDelete = nil }
            Button("Delete", role: .destructive) {
                guard let device = pendingDelete else { return }
                do {
                    try store.remove(device)
                    for session in sessions.filter({ $0.device.id == device.id }) { close(session) }
                } catch { self.error = error.localizedDescription }
                pendingDelete = nil
            }
        } message: { Text("The saved connection and its Keychain credentials will be removed.") }
        .alert("Tevorix VNC", isPresented: Binding(get: { error != nil || store.error != nil }, set: { if !$0 { error = nil; store.error = nil } })) {
            Button("OK", role: .cancel) { error = nil; store.error = nil }
        } message: { Text(error ?? store.error ?? "") }
        .onDisappear { sessions.forEach { $0.disconnect() } }
    }
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                Brand.image("RemoteIcon").resizable().scaledToFit().frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 0) {
                    Text("TEVORIX").font(Brand.body(15, weight: .bold)).tracking(1.9)
                    Text("VNC").font(Brand.body(10, weight: .semibold)).tracking(3).foregroundStyle(brand.accent)
                }
            }.padding(.bottom, 13)
            VStack(alignment: .leading, spacing: 5) {
                Text("WORKSPACE").font(Brand.body(11, weight: .semibold)).tracking(1.4)
                    .foregroundStyle(brand.secondary).padding(.leading, 11).padding(.bottom, 4)
                nav("All devices", "display", .all, count: store.devices.count)
                nav("Favorites", "star", .favorites, count: store.devices.filter(\.favorite).count)
                nav("Recent", "clock.arrow.circlepath", .recent, count: store.devices.filter { $0.lastConnected != nil }.count)
            }
            if !groups.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("GROUPS").font(Brand.body(11, weight: .semibold)).tracking(1.4)
                        .foregroundStyle(brand.secondary).padding(.leading, 11).padding(.bottom, 4)
                    ForEach(groups, id: \.self) { name in
                        nav(name, "folder", .group(name), count: store.devices.filter { $0.group == name }.count)
                    }
                }
            }
            Spacer()
            VStack(alignment: .leading, spacing: 7) {
                Divider()
                Label("Credentials in Keychain", systemImage: "lock.shield")
                    .font(Brand.body(12)).foregroundStyle(brand.secondary)
                Text("Local connections · LAN / VPN").font(Brand.body(11)).foregroundStyle(brand.secondary)
            }
        }.padding(18).frame(maxHeight: .infinity).background(brand.surface)
    }
    private func nav(_ label: String, _ icon: String, _ target: Section, count: Int) -> some View {
        Button {
            section = target; selectedSession = nil
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).frame(width: 20)
                Text(label).lineLimit(1)
                Spacer()
                Text("\(count)").font(Brand.body(12)).foregroundStyle(brand.secondary)
            }
            .padding(.horizontal, 11).padding(.vertical, 11)
            .foregroundStyle(section == target && selectedSession == nil ? brand.accent : brand.text)
            .background(section == target && selectedSession == nil ? brand.accent.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain)
    }
    private var tabs: some View {
        HStack(spacing: 8) {
            Button { selectedSession = nil } label: {
                Label("Devices", systemImage: "square.grid.2x2").padding(.horizontal, 12).padding(.vertical, 8)
                    .foregroundStyle(selectedSession == nil ? brand.accent : brand.secondary)
                    .background(selectedSession == nil ? brand.accent.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 8))
            }.buttonStyle(.plain)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(sessions) { session in
                        SessionTab(session: session, selected: selectedSession == session.id, brand: brand,
                                   select: { selectedSession = session.id }, close: { close(session) })
                    }
                }
            }
            Spacer(minLength: 0)
            Button { newDevice() } label: { Image(systemName: "plus").padding(7) }
                .buttonStyle(.plain).help("Add device")
        }.padding(12).background(brand.surface)
    }
    private var deviceList: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(section.title).font(Brand.heading())
                    Text("\(filtered.count) saved \(filtered.count == 1 ? "device" : "devices")")
                        .foregroundStyle(brand.secondary).font(Brand.body(13))
                }
                Spacer()
                Button { newDevice() } label: {
                    Label("Add device", systemImage: "plus")
                        .font(Brand.body(14, weight: .semibold)).padding(.horizontal, 18).padding(.vertical, 11)
                        .foregroundStyle(brand.onAccent).background(brand.accent, in: RoundedRectangle(cornerRadius: 12))
                }.buttonStyle(.plain).keyboardShortcut("n", modifiers: .command)
            }
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass").foregroundStyle(brand.secondary)
                TextField("Search name, host or group", text: $search).textFieldStyle(.plain)
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(brand.secondary) }.buttonStyle(.plain)
                }
            }.padding(12).background(brand.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(brand.border))
            if filtered.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "display").font(.system(size: 42, weight: .light)).foregroundStyle(brand.accent)
                    Text(store.devices.isEmpty ? "Add your first device" : "No matching devices").font(Brand.heading(23))
                    Text(store.devices.isEmpty ? "Save a hostname or IP address and connect to your VNC server." : "Try another search or select All devices.")
                        .foregroundStyle(brand.secondary).multilineTextAlignment(.center)
                    if store.devices.isEmpty { Button("Add device") { newDevice() }.tint(brand.accent) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 9) {
                        ForEach(filtered) { device in
                            DeviceRow(device: device, brand: brand,
                                      connect: { connect(device) }, edit: { edit(device) },
                                      favorite: { store.toggleFavorite(device.id) }, delete: { pendingDelete = device })
                        }
                    }.padding(.bottom, 10)
                }
            }
            HStack {
                Image(systemName: "lock.shield")
                Text("Passwords are stored securely in your Mac's Keychain.")
                Spacer()
                Text("VNC / RFB")
            }.font(Brand.body(12)).foregroundStyle(brand.secondary)
        }.padding(27).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func newDevice() {
        var device = Device()
        if case .group(let name) = section { device.group = name }
        editor = EditorRequest(device: device, credential: Credential(), isNew: true)
    }
    private func edit(_ device: Device) {
        do { editor = EditorRequest(device: device, credential: try Keychain.read(device.id) ?? Credential(), isNew: false) }
        catch { self.error = error.localizedDescription }
    }
    private func connect(_ device: Device) {
        if let existing = sessions.first(where: { $0.device.id == device.id && ($0.status == .connected || $0.status == .connecting) }) {
            selectedSession = existing.id; return
        }
        do {
            if let saved = try Keychain.read(device.id) { start(device, saved) }
            else { credentials = CredentialRequest(device: device) }
        } catch { self.error = error.localizedDescription }
    }
    private func start(_ device: Device, _ credential: Credential) {
        for old in sessions.filter({ $0.device.id == device.id }) { close(old) }
        let session = VNCSession(device: device)
        sessions.append(session); selectedSession = session.id
        session.start(credential) { store.connected(device.id) }
    }
    private func close(_ session: VNCSession) {
        session.disconnect()
        sessions.removeAll { $0.id == session.id }
        if selectedSession == session.id { selectedSession = nil }
    }
    private func reconnect(_ session: VNCSession) {
        let device = store.devices.first(where: { $0.id == session.device.id }) ?? session.device
        close(session); connect(device)
    }
}
private struct DeviceRow: View {
    let device: Device
    let brand: Brand
    let connect: () -> Void, edit: () -> Void, favorite: () -> Void, delete: () -> Void
    var body: some View {
        HStack(spacing: 15) {
            Image(systemName: "display").font(.system(size: 24, weight: .light))
                .foregroundStyle(brand.accent).frame(width: 50, height: 50)
                .background(brand.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 4) {
                Text(device.name).font(Brand.body(16, weight: .semibold)).lineLimit(1)
                Text("\(device.host):\(device.port)").font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(brand.secondary).lineLimit(1)
                HStack(spacing: 9) {
                    if !device.group.isEmpty { Label(device.group, systemImage: "folder") }
                    if device.remember { Label("Remembered", systemImage: "lock") }
                    if let date = device.lastConnected { Text(date, style: .relative) }
                }.font(Brand.body(11)).foregroundStyle(brand.secondary).lineLimit(1)
            }
            Spacer()
            Button(action: favorite) { Image(systemName: device.favorite ? "star.fill" : "star").foregroundStyle(device.favorite ? brand.accent : brand.secondary) }
                .buttonStyle(.plain).help("Toggle favorite")
            Button(action: connect) {
                Label("Connect", systemImage: "arrow.up.right.square").font(Brand.body(13, weight: .semibold))
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .foregroundStyle(brand.accent).background(brand.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
            }.buttonStyle(.plain)
            Menu {
                Button("Edit connection", action: edit)
                Button(device.favorite ? "Remove from favorites" : "Add to favorites", action: favorite)
                Divider()
                Button("Delete", role: .destructive, action: delete)
            } label: { Image(systemName: "ellipsis.circle").font(.system(size: 18)).foregroundStyle(brand.secondary) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }.padding(14)
            .background(brand.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(brand.border))
            .contextMenu { Button("Connect", action: connect); Button("Edit", action: edit); Button("Delete", role: .destructive, action: delete) }
    }
}
private struct SessionTab: View {
    @ObservedObject var session: VNCSession
    let selected: Bool, brand: Brand
    let select: () -> Void, close: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            Button(action: select) {
                HStack(spacing: 7) {
                    Circle().fill(session.status == .connected ? brand.success : brand.secondary).frame(width: 7, height: 7)
                    Text(session.device.name).lineLimit(1)
                }
            }.buttonStyle(.plain)
            Button(action: close) { Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)) }.buttonStyle(.plain)
        }.padding(.horizontal, 11).padding(.vertical, 8)
            .foregroundStyle(selected ? brand.accent : brand.secondary)
            .background(selected ? brand.accent.opacity(0.12) : brand.elevated, in: RoundedRectangle(cornerRadius: 8))
    }
}
private struct SessionPane: View {
    @ObservedObject var session: VNCSession
    let brand: Brand
    let reconnect: () -> Void, disconnect: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.device.name).font(Brand.body(15, weight: .semibold))
                    Text("\(session.device.host):\(session.device.port) · \(session.status.label)")
                        .font(Brand.body(12)).foregroundStyle(brand.secondary)
                }
                Spacer()
                Toggle("View only", isOn: Binding(get: { session.readOnly }, set: { session.readOnly = $0 }))
                    .toggleStyle(.switch).controlSize(.small)
                Button { if let text = NSPasteboard.general.string(forType: .string), text.utf8.count <= 1048576 { session.enqueue(.clipboard(text)) } } label: { Image(systemName: "clipboard") }
                    .help("Send Mac clipboard to remote").disabled(session.status != .connected || session.readOnly)
                Button { if let text = session.remoteClipboard { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) } } label: { Image(systemName: "document.on.clipboard") }
                    .help("Copy remote clipboard to Mac").disabled(session.remoteClipboard == nil)
                Button { NSApp.keyWindow?.toggleFullScreen(nil) } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }.help("Toggle fullscreen")
                Button("Disconnect", action: disconnect).tint(brand.danger)
            }.padding(12).background(brand.surface)
            if session.status == .connected {
                RemoteDesktop(session: session).background(Color.black)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay {
                        if session.frame == nil { ProgressView("Waiting for desktop…").foregroundStyle(.white).allowsHitTesting(false) }
                    }
            } else {
                VStack(spacing: 13) {
                    if session.status == .connecting { ProgressView(); Text("Connecting to \(session.device.name)…").font(Brand.heading(22)) }
                    else {
                        Image(systemName: "network.slash").font(.system(size: 40)).foregroundStyle(brand.accent)
                        Text(session.status.label).font(Brand.heading(22))
                        if case .failed(let message) = session.status { Text(message).foregroundStyle(brand.secondary).multilineTextAlignment(.center) }
                        Button("Reconnect", action: reconnect).tint(brand.accent)
                    }
                }.padding(40).frame(maxWidth: .infinity, maxHeight: .infinity).background(brand.bg)
            }
            HStack {
                Text(session.readOnly ? "View only" : "Click the remote desktop to focus keyboard input")
                Spacer()
                if let frame = session.frame { Text("\(frame.width) × \(frame.height) · Fit to window") }
            }.font(Brand.body(11)).foregroundStyle(brand.secondary).padding(9).background(brand.surface)
        }
    }
}
