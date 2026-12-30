<div align="center">
<img src="Sources/TevorixRemote/Resources/Brand/RemoteIcon.png" width="116" alt="Tevorix VNC">

# Tevorix VNC

A native macOS VNC viewer for the machines you connect to every day.

[Website](https://vnc.tevorixlabs.com) · [Build on your Mac](#build-on-your-mac) · [Connect a device](#connect-a-device) · [Security](SECURITY.md) · [Privacy](PRIVACY.md)
</div>

Save a Raspberry Pi, Linux workstation or other VNC host once. Next time, open it from Favorites or Recent, then switch between live desktops in tabs. Tevorix VNC connects directly to the address you enter. It requires no Tevorix account or relay. It cannot connect to an AnyDesk ID or provide a host agent.


*This project is a source preview. Compatibility varies by server and authentication settings.*

## What you can do

- Organize devices by group, search by name or host, and edit saved connections.
- Save usernames and passwords in macOS Keychain or enter them for each session.
- Connect by LAN address, DNS name or a reachable Tailscale address.
- Use view-only mode, fit the desktop to the window, or enter fullscreen.
- Choose when to send or receive clipboard text.

## Build on your Mac

The Swift package targets macOS 13 or later. Use a Swift 5.9 or newer toolchain, Apple command line tools, Python 3 and [Homebrew](https://brew.sh/). The packaging script sets the minimum OS to the build Mac's version. Homebrew dependencies can impose a newer minimum.

Download the source from GitHub, extract it and open Terminal in the folder containing `Package.swift`. If needed, run `xcode-select --install` first.

```sh
brew install libvncserver libgcrypt pkgconf
bash scripts/build-app.sh
open "dist/Tevorix VNC.app"
```

Move the app into Applications to launch it from the Dock. Keep the source for future builds. The script produces a locally signed build. For development, open `Package.swift` in Xcode. If the compiler cannot find OpenSSL, set `TEVORIX_SSL` to the installed OpenSSL prefix before running the script.

## Connect a device

1. Start a VNC server on a machine you manage. Make sure the Mac can reach it over a trusted network or VPN.
2. Choose **Add device**. Enter a name, the hostname or IP without a URL scheme, and the TCP port (usually 5900).
3. Enter the credentials required by the server. Enable **Remember credentials in Keychain** if desired. Save and select **Connect**.
4. On first use, compare the displayed SHA-256 fingerprint with the server identity obtained through a trusted independent channel. Cancel if you cannot verify it. [Verification instructions](docs/connections.md)
5. Click the remote desktop to focus keyboard input. Use **Disconnect** to close just that session.

## Compatibility

| Server offers | Viewer behavior |
| --- | --- |
| VeNCrypt with X509Plain | Checks the pinned server certificate before sending credentials |
| Encrypted RSA-AES | Checks the server public key. Types 5, 13, 129 and 133 are implemented with simulated test coverage |
| Traditional VNC password | Requires confirmation for each session. Use a trusted VPN or SSH tunnel |
| No authentication or unsupported methods | Refuses the connection |

The viewer requests RFB 3.8 from servers advertising 3.8 or newer. A newer greeting alone does not guarantee compatibility. The client selects a method before login and does not silently retry weaker authentication after failure. Real-device testing of the RSA-AES paths is still needed.

## Project layout

| Path | Purpose |
| --- | --- |
| `Sources/TevorixRemote/` | SwiftUI, AppKit, Keychain and session management |
| `Sources/VNCBridge/` | VNC transport and authentication |
| `scripts/` | Local macOS packaging |
| `website/` | [Cloudflare Worker and deployment guide](website/README.md) |

## Contributing and support

Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request. Report vulnerabilities through [SECURITY.md](SECURITY.md). Please remove identifying information from logs and screenshots.

## License

Original project code is available under [GPL-2.0-or-later](LICENSE). Third-party components have their own terms. See [third-party notices](THIRD_PARTY_NOTICES.md) and the [release checklist](docs/releasing.md) before distributing builds. The Tevorix name and marks identify the upstream project. This license grants no right to imply endorsement.

Built by [Tevorix Labs](https://tevorixlabs.com).
