//
// Tevorix VNC
// Copyright (c) 2026 Tevorix Labs
// SPDX-License-Identifier: GPL-2.0-or-later
//
// See LICENSE for licensing details.
//

#pragma once
// On success the caller owns the returned private socket. No listening port.
int way_open(const char *host,int port,const char *user,const char *pass,
             const char *pin,char fingerprint[96],char error[256]);
