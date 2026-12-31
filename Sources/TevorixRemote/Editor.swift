//
// Tevorix VNC
// Copyright (c) 2026 Tevorix Labs
// SPDX-License-Identifier: GPL-2.0-or-later
//
// See LICENSE for licensing details.
//

import SwiftUI

struct DeviceEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State var device: Device
    @State var credential: Credential
    let isNew: Bool
    let save: (Device, Credential) throws -> Void
    @State private var showPassword = false
    @State private var error: String?
    private var brand: Brand { Brand(dark: scheme == .dark) }
    private var valid: Bool {
        !device.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !device.host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (1...65535).contains(device.port) && !device.host.contains("://")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Brand.image("favicon").resizable().scaledToFit().frame(width: 36, height: 36)
                Text(isNew ? "Add connection" : "Edit connection").font(Brand.heading(25))
                Spacer()
            }
            Form {
                Section("Connection") {
                    TextField("Device name", text: $device.name, prompt: Text("Studio Mac"))
                    TextField("Hostname or IP", text: $device.host, prompt: Text("studio.local"))
                    TextField("Port", value: $device.port, format: .number.grouping(.never))
                    TextField("Group", text: $device.group, prompt: Text("Home lab"))
                }
                Section("Authentication") {
                    LabeledContent("Security", value: "Automatic")
                    TextField("Username (if required)", text: $credential.username)
                    HStack {
                        if showPassword { TextField("Password", text: $credential.password) }
                        else { SecureField("Password", text: $credential.password) }
                        Button { showPassword.toggle() } label: { Image(systemName: showPassword ? "eye.slash" : "eye") }.buttonStyle(.borderless)
                    }
                    Toggle("Remember credentials in Keychain", isOn: $device.remember)
                }
                Section("Preferences") {
                    Toggle("Favorite", isOn: $device.favorite)
                    Toggle("View only by default", isOn: $device.readOnly)
                }
            }.formStyle(.grouped).tint(brand.accent)
            Text("Only connect to a trusted device on LAN or an encrypted VPN such as Tailscale. Traditional VNC is not encrypted.")
                .font(Brand.body(12)).foregroundStyle(brand.secondary)
            if let error { Text(error).foregroundStyle(brand.danger).font(Brand.body(12)) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(isNew ? "Save device" : "Save changes") {
                    device.host = device.host.trimmingCharacters(in: .whitespacesAndNewlines)
                    device.name = device.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    device.group = device.group.trimmingCharacters(in: .whitespacesAndNewlines)
                    do { try save(device, credential) } catch { self.error = error.localizedDescription }
                }.keyboardShortcut(.defaultAction).disabled(!valid).tint(brand.accent)
            }
        }.padding(24).frame(width: 545, height: 620).background(brand.bg).foregroundStyle(brand.text)
    }
}
struct CredentialPrompt: View {
    @Environment(\.dismiss) private var dismiss
    @State private var credential = Credential()
    @State private var remember = false
    @State private var error: String?
    let device: Device
    let connect: (Credential, Bool) throws -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Connect to \(device.name)").font(Brand.heading(23))
            Text("\(device.host):\(device.port)").foregroundStyle(.secondary)
            TextField("Username (optional)", text: $credential.username)
            SecureField("Password", text: $credential.password)
            Toggle("Remember in Keychain", isOn: $remember)
            if let error { Text(error).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Connect") { do { try connect(credential, remember) } catch { self.error = error.localizedDescription } }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 400)
    }
}
