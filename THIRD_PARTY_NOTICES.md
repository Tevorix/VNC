# Dependency inventory

This document tracks dependencies for source builds. It does not replace the license texts, notices or source materials required with a distributed binary.

| Component | Purpose | Upstream terms to review |
| --- | --- | --- |
| [LibVNCClient](https://github.com/LibVNC/libvncserver) | RFB viewer | GPL. Check the precise terms of each linked source file and version |
| [OpenSSL](https://openssl-library.org/) | TLS and public key operations | Apache-2.0 for 3.x and 4.x |
| [Libgcrypt](https://www.gnupg.org/software/libgcrypt/) | Symmetric encryption | LGPL for the library. Check the installed version and accompanying notices |
| [Libgpg-error](https://www.gnupg.org/software/libgpg-error/) | Dependency of Libgcrypt | Check upstream copying and license documents for the linked library |

Homebrew may link additional compression, image and other libraries. Inventory the exact files in each release and collect their matching sources and licenses. Verify whether the linked GPL components permit GPLv3 or have applicable exceptions before combining them with Apache-2.0 code. Do not assume a GPL-2.0-only dependency can be distributed with Apache-2.0 code.

Apple frameworks are provided by macOS. The site uses locally available Source Sans 3 and Source Serif 4 with system fallbacks. The website includes no third-party font binaries. If bundling fonts, include their license files.

Tevorix Labs supplied the brand assets. The VNC icon is an adaptation of the Tevorix mark.
