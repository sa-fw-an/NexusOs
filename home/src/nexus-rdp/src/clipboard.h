/* nexus-rdp: Wayland clipboard backend (ext-data-control-v1) */
#pragma once
#include <stddef.h>
#include "common.h"

struct nx_wl;
struct nx_wlclip;

#define NX_CLIP_MARKER "application/x-nexus-rdp-owned"

struct nx_wlclip_cbs {
	/* a local app took the clipboard (mimes valid during the call; n = 0 means cleared) */
	void (*selection)(void *user, const char *const *mimes, int n);
	/* a local app pastes from our source: write the data to fd, then close it */
	void (*send)(void *user, const char *mime, int fd);
};

struct nx_wlclip *nx_wlclip_new(struct nx_wl *wl, const struct nx_wlclip_cbs *cbs, void *user);
void nx_wlclip_free(struct nx_wlclip *c);
/* read the current local selection as `mime` (blocking, with timeout). Caller frees *data */
int nx_wlclip_receive(struct nx_wlclip *c, const char *mime, uint8_t **data, size_t *len,
                      int timeout_ms);
/* offer these mime types as the local clipboard (we become the owner) */
void nx_wlclip_set(struct nx_wlclip *c, const char *const *mimes, int n);
bool nx_wlclip_has(struct nx_wlclip *c, const char *mime);
