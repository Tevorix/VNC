# Privacy

## Desktop application

The viewer stores names, hosts, ports, groups, preferences and recent connection times in `~/Library/Application Support/Tevorix Remote/devices.json`. This file is readable by your macOS user and may appear in backups. Saved credentials are separate macOS Keychain entries under `com.tevorixlabs.remote.credentials`. Temporary credentials are used in memory. Appearance preferences and verified fingerprints are stored in app preferences.

Connecting sends data to the selected server, including authentication data and remote input. The server provides screen contents and can send clipboard data to the app. Clipboard buttons transfer text to or from the Mac pasteboard. Server operators and network providers have their own policies. Use only devices you trust and have permission to access.

The supplied viewer has no Tevorix analytics or account service. Diagnostic output can include network and connection details. Check logs before sharing them. A VPN such as Tailscale is configured separately.

## Removing your data

Delete a profile in the viewer to remove its saved connection and associated Keychain entry. Old fingerprint preferences may remain. To reset preferences for the packaged app, quit it and run `defaults delete com.tevorixlabs.remote`. This removes all app preferences including previously trusted identities. Removing the app alone may leave profiles and Keychain items on the Mac.

## Website

The supplied Worker serves embedded assets without analytics scripts, tracking pixels or application cookies. Cloudflare processes requests to deliver the site and may retain operational logs depending on the operator's configuration. Following external links or downloading a release sends a request to the destination, such as GitHub.

Contact [Tevorix Labs](https://tevorixlabs.com) for privacy questions. Never include passwords or private keys.
