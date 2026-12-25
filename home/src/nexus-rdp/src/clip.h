/* nexus-rdp: clipboard channel (CLIPRDR) */
#pragma once
#include <winpr/synch.h>
HANDLE nx_clip_wake_handle(void); /* NULL = no reader at work */
void nx_clip_tick(void);          /* finished reads, unanswered requests */
#include <winpr/wtypes.h>
struct nx_peer;
struct nx_clip;
struct nx_clip *nx_clip_open(struct nx_peer *p);
HANDLE nx_clip_handle(struct nx_clip *c);
BOOL nx_clip_check(struct nx_clip *c);
void nx_clip_close(struct nx_clip *c);
