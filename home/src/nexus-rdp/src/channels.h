/* nexus-rdp: optional per-peer channels (clipboard, audio, mic, touch).
 * Each channel module plugs in here so peer.c stays small. */
#pragma once
#include <winpr/wtypes.h>
struct nx_peer;
void nx_channels_activated(struct nx_peer *p);   /* static channels (cliprdr, rdpsnd) */
void nx_channels_dynvc_ready(struct nx_peer *p); /* dynamic channels (audin, rdpei) */
DWORD nx_channels_handles(struct nx_peer *p, HANDLE *h, DWORD max);
BOOL nx_channels_check(struct nx_peer *p);
void nx_channels_close(struct nx_peer *p);
