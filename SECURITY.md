# Security policy

The default branch is the current development line. The authentication implementation has not received an independent security audit.

## Report a vulnerability privately

Use **Security → Report a vulnerability** in the GitHub repository. If unavailable, email contact@tevorixlabs.com with the subject “Tevorix VNC security report” to arrange a private exchange. Do not post sensitive details in a public issue.

Include the affected commit or version, OS, server family, impact and a minimal reproduction with synthetic data. Omit passwords, private keys, live hostnames, addresses, screenshots of real desktops and unredacted logs.

## Operating safely

- Use an authorized host on a trusted network or encrypted VPN. Avoid exposing VNC directly to the internet.
- Check first-use fingerprints over an independently authenticated channel. A changed identity requires investigation before you establish trust again.
- Traditional password mode lacks VNC session encryption and uses only the first eight password bytes. Use a dedicated password and encrypted tunnel.
- Server-supplied desktop and clipboard data are untrusted. Inspect clipboard contents before pasting into a terminal.
