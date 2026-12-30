/* The lock state reaches the owner of the connection: locked before we connect, unlock, lock again.
 * A small compositor that only has the globals the server insists on. */
#include <pthread.h>
#include <stdlib.h>
#include <unistd.h>
#include <wayland-server.h>
#include "wl.h"

extern const struct wl_interface ext_image_copy_capture_manager_v1_interface, ext_output_image_capture_source_manager_v1_interface,
    zwlr_virtual_pointer_manager_v1_interface, zwp_virtual_keyboard_manager_v1_interface, hyprland_lock_notifier_v1_interface,
    hyprland_lock_notification_v1_interface;
static struct wl_resource *note;
static int stage;

static void nop(struct wl_client *c, struct wl_resource *r) {}
static void get_note(struct wl_client *c, struct wl_resource *r, uint32_t id)
{
	static const void *const impl[] = { nop };
	note = wl_resource_create(c, &hyprland_lock_notification_v1_interface, 1, id);
	wl_resource_set_implementation(note, impl, NULL, NULL);
	wl_resource_post_event(note, 0); /* already locked */
}
static const void *const mgr_impl[] = { nop, get_note };
static void bind_any(struct wl_client *c, void *data, uint32_t v, uint32_t id)
{
	const struct wl_interface *i = data;
	struct wl_resource *r = wl_resource_create(c, i, (int)v, id);
	if (i == &hyprland_lock_notifier_v1_interface)
		wl_resource_set_implementation(r, mgr_impl, NULL, NULL);
}
static int timer(void *d)
{
	if (note)
		wl_resource_post_event(note, stage++ % 2 ? 0 : 1);
	wl_event_source_timer_update(*(struct wl_event_source **)d, 50);
	return 0;
}
static void *compositor(void *d) { wl_display_run(d); return NULL; }

static int seen[8], nseen;
static void on_lock(bool l) { if (nseen < 8) seen[nseen++] = l; }

int main(void)
{
	char dir[] = "/tmp/nexus-rdp-lock-XXXXXX";
	if (!mkdtemp(dir))
		return 2;
	setenv("XDG_RUNTIME_DIR", dir, 1);
	struct wl_display *d = wl_display_create();
	const char *sock = wl_display_add_socket_auto(d);
	if (!sock)
		return 2;
	setenv("WAYLAND_DISPLAY", sock, 1);
	wl_display_init_shm(d);
	const struct wl_interface *all[] = { &wl_seat_interface, &ext_image_copy_capture_manager_v1_interface,
		                             &ext_output_image_capture_source_manager_v1_interface, &zwlr_virtual_pointer_manager_v1_interface,
		                             &zwp_virtual_keyboard_manager_v1_interface, &hyprland_lock_notifier_v1_interface };
	for (size_t i = 0; i < sizeof(all) / sizeof(all[0]); i++)
		wl_global_create(d, all[i], 1, (void *)all[i], bind_any);
	struct wl_event_source *src;
	src = wl_event_loop_add_timer(wl_display_get_event_loop(d), timer, &src);
	wl_event_source_timer_update(src, 1500);
	pthread_t th;
	pthread_create(&th, NULL, compositor, d);
	alarm(10);
	struct nx_wl *wl = nx_wl_connect();
	if (!wl || !wl->locked) {
		fprintf(stderr, "locked before the connection: not seen\n");
		return 1;
	}
	wl->on_lock = on_lock;
	while (nseen < 3)
		if (nx_wl_dispatch(wl) < 0)
			return 1;
	unlink(dir);
	return seen[0] == 0 && seen[1] == 1 && seen[2] == 0 ? 0 : 1;
}
