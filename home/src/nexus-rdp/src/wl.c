/* nexus-rdp: Wayland connection + globals */
#include <stdlib.h>
#include <string.h>
#include <poll.h>
#include <errno.h>
#include "wl.h"
#include "ext-image-copy-capture-v1-client-protocol.h"
#include "ext-image-capture-source-v1-client-protocol.h"
#include "ext-data-control-v1-client-protocol.h"
#include "wlr-virtual-pointer-unstable-v1-client-protocol.h"
#include "virtual-keyboard-unstable-v1-client-protocol.h"
#include "linux-dmabuf-v1-client-protocol.h"
#include "hyprland-lock-notify-v1-client-protocol.h"

static void out_geometry(void *d, struct wl_output *o, int32_t x, int32_t y, int32_t pw, int32_t ph,
                         int32_t sub, const char *make, const char *model, int32_t tr) {}
static void out_mode(void *d, struct wl_output *o, uint32_t flags, int32_t w, int32_t h, int32_t r)
{
	struct nx_output *no = d;
	if (flags & WL_OUTPUT_MODE_CURRENT) {
		no->width = w;
		no->height = h;
	}
}
static void out_done(void *d, struct wl_output *o) {}
static void out_scale(void *d, struct wl_output *o, int32_t s) {}
static void out_name(void *d, struct wl_output *o, const char *name)
{
	struct nx_output *no = d;
	snprintf(no->name, sizeof(no->name), "%s", name);
}
static void out_desc(void *d, struct wl_output *o, const char *desc) {}
static const struct wl_output_listener out_listener = {
	.geometry = out_geometry, .mode = out_mode, .done = out_done,
	.scale = out_scale, .name = out_name, .description = out_desc,
};

static void lock_change(struct nx_wl *wl, bool locked)
{
	wl->locked = locked;
	if (wl->on_lock)
		wl->on_lock(locked);
}
static void on_locked(void *d, struct hyprland_lock_notification_v1 *n) { lock_change(d, true); }
static void on_unlocked(void *d, struct hyprland_lock_notification_v1 *n) { lock_change(d, false); }
static const struct hyprland_lock_notification_v1_listener lock_listener = { on_locked, on_unlocked };

static void reg_global(void *data, struct wl_registry *reg, uint32_t name, const char *iface,
                       uint32_t ver)
{
	struct nx_wl *wl = data;
#define BIND(ptr, ifc, maxv) ptr = wl_registry_bind(reg, name, &ifc, ver < (maxv) ? ver : (maxv))
	if (!strcmp(iface, wl_shm_interface.name))
		BIND(wl->shm, wl_shm_interface, 1);
	else if (!strcmp(iface, wl_seat_interface.name) && !wl->seat)
		BIND(wl->seat, wl_seat_interface, 7);
	else if (!strcmp(iface, ext_image_copy_capture_manager_v1_interface.name))
		BIND(wl->copy_mgr, ext_image_copy_capture_manager_v1_interface, 1);
	else if (!strcmp(iface, ext_output_image_capture_source_manager_v1_interface.name))
		BIND(wl->src_mgr, ext_output_image_capture_source_manager_v1_interface, 1);
	else if (!strcmp(iface, zwlr_virtual_pointer_manager_v1_interface.name)) {
		BIND(wl->vptr_mgr, zwlr_virtual_pointer_manager_v1_interface, 2);
		wl->vptr_ver = ver < 2 ? ver : 2;
	} else if (!strcmp(iface, zwp_virtual_keyboard_manager_v1_interface.name))
		BIND(wl->vkbd_mgr, zwp_virtual_keyboard_manager_v1_interface, 1);
	else if (!strcmp(iface, zwp_linux_dmabuf_v1_interface.name))
		BIND(wl->dmabuf, zwp_linux_dmabuf_v1_interface, 4);
	else if (!strcmp(iface, ext_data_control_manager_v1_interface.name))
		BIND(wl->dc_mgr, ext_data_control_manager_v1_interface, 1);
	else if (!strcmp(iface, hyprland_lock_notifier_v1_interface.name) && !wl->lock_mgr) {
		BIND(wl->lock_mgr, hyprland_lock_notifier_v1_interface, 1);
		wl->lock_note = hyprland_lock_notifier_v1_get_lock_notification(wl->lock_mgr); /* tells at once if locked */
		hyprland_lock_notification_v1_add_listener(wl->lock_note, &lock_listener, wl);
	} else if (!strcmp(iface, wl_output_interface.name)) {
		if (ver < 4)
			return; /* need wl_output.name */
		struct nx_output *no = calloc(1, sizeof(*no));
		no->global = name;
		no->wl = wl_registry_bind(reg, name, &wl_output_interface, 4);
		wl_output_add_listener(no->wl, &out_listener, no);
		wl_list_insert(&wl->outputs, &no->link);
	}
#undef BIND
}

static void reg_remove(void *data, struct wl_registry *reg, uint32_t name)
{
	struct nx_wl *wl = data;
	struct nx_output *no, *tmp;
	wl_list_for_each_safe(no, tmp, &wl->outputs, link)
	{
		if (no->global == name) {
			NX_LOG("output %s removed", no->name);
			wl_list_remove(&no->link);
			wl_output_release(no->wl);
			no->wl = NULL;
			/* the session, its captures and the input devices may still hold this pointer:
			 * mark it gone (nx_session_tick ends the session) and free it only at exit */
			no->gone = true;
			wl_list_insert(&wl->dead, &no->link);
		}
	}
}

static const struct wl_registry_listener reg_listener = { reg_global, reg_remove };

struct nx_wl *nx_wl_connect(void)
{
	struct nx_wl *wl = calloc(1, sizeof(*wl));
	wl_list_init(&wl->outputs);
	wl_list_init(&wl->dead);
	wl->dpy = wl_display_connect(NULL);
	if (!wl->dpy) {
		NX_ERR("cannot connect to Wayland display (WAYLAND_DISPLAY=%s)",
		       getenv("WAYLAND_DISPLAY") ? getenv("WAYLAND_DISPLAY") : "");
		free(wl);
		return NULL;
	}
	wl->reg = wl_display_get_registry(wl->dpy);
	wl_registry_add_listener(wl->reg, &reg_listener, wl);
	wl_display_roundtrip(wl->dpy);
	wl_display_roundtrip(wl->dpy);
	NX_LOG("wayland: copy_capture=%s vptr=%s(v%u) vkbd=%s data_control=%s dmabuf=%s lock=%s",
	       wl->copy_mgr && wl->src_mgr ? "yes" : "NO", wl->vptr_mgr ? "yes" : "NO", wl->vptr_ver,
	       wl->vkbd_mgr ? "yes" : "NO", wl->dc_mgr ? "yes" : "no", wl->dmabuf ? "yes" : "no",
	       wl->lock_note ? "yes" : "no");
	if (!wl->copy_mgr || !wl->src_mgr || !wl->vptr_mgr || !wl->vkbd_mgr || !wl->shm || !wl->seat) {
		NX_ERR("compositor lacks required protocols");
		nx_wl_free(wl);
		return NULL;
	}
	return wl;
}

void nx_wl_free(struct nx_wl *wl)
{
	if (!wl)
		return;
	struct nx_output *no, *tmp;
	wl_list_for_each_safe(no, tmp, &wl->dead, link)
	{
		wl_list_remove(&no->link);
		free(no);
	}
	if (wl->dpy)
		wl_display_disconnect(wl->dpy);
	free(wl);
}

int nx_wl_fd(struct nx_wl *wl) { return wl_display_get_fd(wl->dpy); }

int nx_wl_dispatch(struct nx_wl *wl)
{
	/* fd is readable: read + dispatch, then flush whatever the handlers queued */
	if (wl_display_dispatch(wl->dpy) < 0)
		return -1;
	return wl_display_flush(wl->dpy) < 0 && errno != EAGAIN ? -1 : 0;
}

struct nx_output *nx_wl_wait_output(struct nx_wl *wl, const char *name, int timeout_ms)
{
	uint64_t deadline = nx_now_us() + (uint64_t)timeout_ms * 1000;
	do {
		wl_display_roundtrip(wl->dpy);
		wl_display_roundtrip(wl->dpy);
		struct nx_output *no;
		wl_list_for_each(no, &wl->outputs, link)
		{
			if (!strcmp(no->name, name) && no->width > 0)
				return no;
		}
		poll(NULL, 0, 20);
	} while (nx_now_us() < deadline);
	return NULL;
}
