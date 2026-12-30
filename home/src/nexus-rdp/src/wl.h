/* nexus-rdp: Wayland connection + globals (compositor backend core) */
#pragma once
#include <wayland-client.h>
#include "common.h"

struct nx_output {
	struct wl_output *wl;
	uint32_t global;
	char name[64];
	int width, height; /* current mode, physical px */
	bool gone;         /* the compositor removed it (struct kept alive: sessions may still point here) */
	struct wl_list link;
};

struct nx_wl {
	struct wl_display *dpy;
	struct wl_registry *reg;
	struct wl_shm *shm;
	struct wl_seat *seat;
	struct ext_image_copy_capture_manager_v1 *copy_mgr;
	struct ext_output_image_capture_source_manager_v1 *src_mgr;
	struct zwlr_virtual_pointer_manager_v1 *vptr_mgr;
	uint32_t vptr_ver;
	struct zwp_virtual_keyboard_manager_v1 *vkbd_mgr;
	struct ext_data_control_manager_v1 *dc_mgr;
	struct zwp_linux_dmabuf_v1 *dmabuf;
	struct hyprland_lock_notifier_v1 *lock_mgr;
	struct hyprland_lock_notification_v1 *lock_note;
	bool locked;            /* false when the compositor does not tell */
	void (*on_lock)(bool);  /* set by the owner; called from nx_wl_dispatch */
	struct wl_list outputs; /* nx_output.link */
	struct wl_list dead;    /* removed outputs, freed in nx_wl_free (no dangling m->out) */
};

struct nx_wl *nx_wl_connect(void);
void nx_wl_free(struct nx_wl *wl);
int nx_wl_fd(struct nx_wl *wl);
/* read + dispatch pending events; returns -1 on fatal error */
int nx_wl_dispatch(struct nx_wl *wl);
/* wait (with roundtrips) until an output with this name is known; NULL on timeout */
struct nx_output *nx_wl_wait_output(struct nx_wl *wl, const char *name, int timeout_ms);
