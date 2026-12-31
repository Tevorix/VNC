//
// Tevorix VNC
// Copyright (c) 2026 Tevorix Labs
// SPDX-License-Identifier: GPL-2.0-or-later
//
// See LICENSE for licensing details.
//

#ifndef TEVORIX_VNC_BRIDGE_H
#define TEVORIX_VNC_BRIDGE_H
#include <stdint.h>
#include <stddef.h>
typedef struct TVSession TVSession;
TVSession *tv_create(void);
const char *tv_fingerprint(TVSession *s);
const char *tv_error(TVSession *s);
int tv_connect(TVSession *s, const char *pin, const char *host, int port, const char *username, const char *password);
int tv_step(TVSession *s); /* -1: lost connection; 0: idle; 1: frame pending */
const uint8_t *tv_pixels(TVSession *s);
int tv_width(TVSession *s);
int tv_height(TVSession *s);
int tv_pointer(TVSession *s, int x, int y, int mask);
int tv_key(TVSession *s, uint32_t key, int down);
int tv_send_clipboard(TVSession *s, const char *bytes, int length);
const char *tv_clipboard(TVSession *s, int *length);
void tv_clear_clipboard(TVSession *s);
void tv_destroy(TVSession *s);
#endif
