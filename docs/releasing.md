# Release checklist

## Before publishing the source

- [ ] Confirm the proposed GPL-2.0-or-later grant, copyright ownership, asset permissions and private contact address. Review dependency compatibility separately.
- [ ] Apply the four automatic negotiation source updates. Verify that local and published source match. Keep the current tabbed UI.
- [ ] Replace personal device examples, usernames and IP addresses in the whole repository and its history. Review staged content, including screenshots and hidden files. The original editor prompts may need generic examples.
- [ ] Enable GitHub private vulnerability reporting. Test the contact route. Review the Actions workflow before enabling it.
- [ ] Confirm the repository owner, repository name and branch in the Worker settings.

## Before distributing a macOS download

- [ ] Record the tag, commit, supported architectures, actual minimum macOS version, Homebrew formulas, checksums and complete build instructions. Update the version in the build script.
- [ ] Run a clean build. Check LAN and VPN sessions, reconnect, multiple tabs, Keychain edits, changed pins, incorrect credentials and blocked downgrades. Have the authentication code independently reviewed.
- [ ] Inspect linked libraries with `otool -L "dist/Tevorix VNC.app/Contents/MacOS/TevorixRemote" "dist/Tevorix VNC.app/Contents/Frameworks/"*.dylib`. Resolve any external Homebrew paths.
- [ ] Complete the dependency review in [third-party notices](../THIRD_PARTY_NOTICES.md). Include applicable license texts, notices, exact corresponding source, modifications and build scripts for the app and bundled libraries. A GitHub-generated source archive alone may be insufficient. Resolve incompatible terms before distributing binaries.
- [ ] Replace local ad-hoc signing for distribution. Sign nested code and the app with Developer ID and hardened runtime. Follow [Apple's notarization guide](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). Staple and validate the ticket.
- [ ] Test the downloaded artifact on a clean Mac without Homebrew. Check Gatekeeper, launch and a real session. Test each advertised architecture.
- [ ] Publish the artifact, SHA-256 checksum and matching source bundle together in a versioned GitHub Release. Test all links before configuring the Worker download.
