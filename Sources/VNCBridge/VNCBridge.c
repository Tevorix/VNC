//
// Tevorix VNC
// Copyright (c) 2026 Tevorix Labs
// SPDX-License-Identifier: GPL-2.0-or-later
//
// See LICENSE for licensing details.
//

#include "VNCBridge.h"
#include "WayTLS.h"
#include <stdio.h>
#include <fcntl.h>
#include <rfb/rfbclient.h>
#include <stdlib.h>
#include <string.h>

struct TVSession {
    rfbClient *client;
    uint8_t *frame;
    char *user, *password, *clipboard;
    int clipboardLength, dirty;
    char fingerprint[96],error[256];
};
static char sessionTag;
static TVSession *session(rfbClient *c) {
    return (TVSession *)rfbClientGetClientData(c, &sessionTag);
}
static rfbBool allocate_frame(rfbClient *c) {
    TVSession *s = session(c);
    if (!s || c->width <= 0 || c->height <= 0 ||
        c->width > 8192 || c->height > 8192 ||
        (size_t)c->width * (size_t)c->height > 16777216) return FALSE;
    uint8_t *newFrame = calloc((size_t)c->width * c->height, 4);
    if (!newFrame) return FALSE;
    free(s->frame);
    s->frame = newFrame;
    c->frameBuffer = newFrame;
    s->dirty = 1;
    return TRUE;
}
static void finished(rfbClient *c) {
    TVSession *s = session(c);
    if (s) s->dirty = 1;
}
static char *get_password(rfbClient *c) {
    TVSession *s = session(c);
    return s && s->password ? strdup(s->password) : NULL;
}
static rfbCredential *get_credential(rfbClient *c, int type) {
    TVSession *s = session(c);
    // WayVNC uses the pinned TLS transport before RFB initialization.
    if (type != rfbCredentialTypeUser || !s) return NULL;
    rfbCredential *cred = calloc(1, sizeof(*cred));
    if (!cred) return NULL;
    cred->userCredential.username = strdup(s->user ? s->user : "");
    cred->userCredential.password = strdup(s->password ? s->password : "");
    if (!cred->userCredential.username || !cred->userCredential.password) {
        free(cred->userCredential.username); free(cred->userCredential.password); free(cred); return NULL;
    }
    return cred;
}
static void cut_text(rfbClient *c, const char *text, int length) {
    TVSession *s = session(c);
    if (!s || length < 0 || length > 1048576) return;
    char *copy = malloc((size_t)length + 1);
    if (!copy) return;
    memcpy(copy, text, length); copy[length] = 0;
    free(s->clipboard); s->clipboard = copy; s->clipboardLength = length;
}
TVSession *tv_create(void) { return calloc(1, sizeof(TVSession)); }
const char *tv_fingerprint(TVSession *s){return s->fingerprint;}
const char *tv_error(TVSession *s){return s->error;}
int tv_connect(TVSession *s, const char *pin, const char *host, int port, const char *username, const char *password) {
    if (!s || s->client || !host || port < 1 || port > 65535) return 0;
    s->user = strdup(username); s->password = strdup(password);
    rfbClient *c = rfbGetClient(8, 3, 4);
    if (!c) return 0;
    s->client = c;
    rfbClientSetClientData(c, &sessionTag, s);
    c->MallocFrameBuffer = allocate_frame;
    c->FinishedFrameBufferUpdate = finished;
    c->GetPassword = get_password;
    c->GetCredential = get_credential;
    c->GotXCutText = cut_text;
    c->canHandleNewFBSize = TRUE;
    c->connectTimeout = 10;
    c->readTimeout = 10;
    c->format.bitsPerPixel = 32; c->format.depth = 24;
    c->format.bigEndian = FALSE; c->format.trueColour = TRUE;
    c->format.redMax = c->format.greenMax = c->format.blueMax = 255;
    c->format.redShift = 0; c->format.greenShift = 8; c->format.blueShift = 16;
    free(c->serverHost); c->serverHost = strdup(host); c->serverPort = port;
    if (!c->serverHost || !s->user || !s->password) {
        rfbClientCleanup(c); s->client = NULL; return 0;
    }
    if(pin){
        const int fd=way_open(host,port,username,password,pin,s->fingerprint,s->error);
        if(fd<0){rfbClientCleanup(c);s->client=NULL;return 0;}
        c->sock=fd;c->listenSpecified=TRUE;
        c->GetCredential=NULL;c->GetPassword=NULL;
        if(fcntl(fd,F_SETFL,O_NONBLOCK)<0){rfbClientCleanup(c);s->client=NULL;return 0;}
        snprintf(s->error,sizeof s->error,"Signed in, but desktop initialization failed.");
    }
    // rfbInitClient owns/frees the client on failure. Our frame remains ours.
    int argc = 1; char program[] = "TevorixRemote"; char *argv[] = {program, NULL};
    if (!rfbInitClient(c, &argc, argv)) { s->client = NULL; return 0; }
    return 1;
}
int tv_step(TVSession *s) {
    if (!s || !s->client) return -1;
    int waiting = WaitForMessage(s->client, 30000);
    if (waiting < 0 || (waiting > 0 && !HandleRFBServerMessage(s->client))) return -1;
    int result = s->dirty; s->dirty = 0; return result;
}
const uint8_t *tv_pixels(TVSession *s) { return s ? s->frame : NULL; }
int tv_width(TVSession *s) { return s && s->client ? s->client->width : 0; }
int tv_height(TVSession *s) { return s && s->client ? s->client->height : 0; }
int tv_pointer(TVSession *s, int x, int y, int mask) {
    return s && s->client && SendPointerEvent(s->client, x, y, mask);
}
int tv_key(TVSession *s, uint32_t key, int down) {
    return s && s->client && SendKeyEvent(s->client, key, down ? TRUE : FALSE);
}
int tv_send_clipboard(TVSession *s, const char *bytes, int length) {
    return s && s->client && length >= 0 && length <= 1048576 &&
           SendClientCutText(s->client, (char *)bytes, length);
}
const char *tv_clipboard(TVSession *s, int *length) {
    if (!s || !s->clipboard) return NULL;
    *length = s->clipboardLength; return s->clipboard;
}
void tv_clear_clipboard(TVSession *s) {
    if (s) { free(s->clipboard); s->clipboard = NULL; s->clipboardLength = 0; }
}
void tv_destroy(TVSession *s) {
    if (!s) return;
    if (s->client) rfbClientCleanup(s->client);
    free(s->frame); free(s->user); free(s->clipboard);
    if (s->password) { volatile char *p = s->password; size_t n = strlen(s->password);
        while (n--) *p++ = 0; free(s->password); }
    free(s);
}
