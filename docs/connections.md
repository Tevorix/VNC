# Checking a connection

Obtain the fingerprint on the server console or through an SSH connection whose host key you already trust. Compare the entire value before choosing **Trust and Connect**. A certificate fingerprint and an RSA public-key fingerprint are different values.

## WayVNC certificate

On the server, locate the active certificate with `sudo grep certificate_file /etc/wayvnc/config`. Resolve relative paths against the active configuration. Adjust the example below for your installation.

```sh
sudo openssl x509 -in /etc/wayvnc/tls_cert.pem -noout -fingerprint -sha256
```

## RSA-AES public key

For a server listening on its loopback interface, run the helper through trusted SSH from this repository. Substitute your account, host and port.

```sh
ssh user@host 'python3 - 5900' < tools/verify-vnc-key.py
```

It reads the public key from the local VNC endpoint without logging in to VNC. Verify that loopback reaches the same service as your remote address. If the keys differ, stop and check the target. Do not send private keys to anyone.

## Troubleshooting

- **Cannot reach the host** — Confirm the server is running and test the configured port from the Mac with `nc -vz HOST 5900`.
- **Unsupported security types** — Record the offered type numbers and server version. Avoid disabling authentication.
- **Changed fingerprint** — Confirm key rotation with the administrator. Once independently verified, create a new profile and verify the replacement fingerprint.
- **Login rejected** — Check the username, keyboard layout and whether the server uses an account password or a separate VNC password.
