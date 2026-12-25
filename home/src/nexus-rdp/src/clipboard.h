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
/* ask for the current local selection as `mime`: a pipe to read it from, -1 = nothing there. The caller closes it. */
int nx_wlclip_open(struct nx_wlclip *c, const char *mime);
/* offer these mime types as the local clipboard (we become the owner) */
void nx_wlclip_set(struct nx_wlclip *c, const char *const *mimes, int n);
bool nx_wlclip_has(struct nx_wlclip *c, const char *mime);
