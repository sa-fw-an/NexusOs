/* Frames that go wrong: the output changes its size under a running frame, and a frame fails without a reason.
 * A small compositor with only what a capture needs. */
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <wayland-server.h>
#include "capture.h"
#include "wl.h"

extern const struct wl_interface ext_image_copy_capture_manager_v1_interface, ext_output_image_capture_source_manager_v1_interface,
    zwlr_virtual_pointer_manager_v1_interface, zwp_virtual_keyboard_manager_v1_interface, ext_image_capture_source_v1_interface,
    ext_image_copy_capture_session_v1_interface, ext_image_copy_capture_frame_v1_interface;

static struct wl_resource *sess;
static int nframes;
static volatile int second; /* what the second frame does: 0 other size, 1 fails */

static void gone(struct wl_client *c, struct wl_resource *r) { wl_resource_destroy(r); }
static void nop(struct wl_client *c, struct wl_resource *r) {}
static void size(int w, int h)
{
	wl_resource_post_event(sess, 0, w, h);
	wl_resource_post_event(sess, 1, WL_SHM_FORMAT_XRGB8888);
	wl_resource_post_event(sess, 4);
}
static void capture(struct wl_client *c, struct wl_resource *r)
{
	if (++nframes == 1)
		wl_resource_post_event(r, 3);
	else if (nframes == 2 && !second) {
		size(320, 240);
		wl_resource_post_event(r, 4, 1);
	} else if (nframes == 2)
		wl_resource_post_event(r, 4, 0);
}
static const void *const frame_impl[] = { gone, nop, nop, capture };
static void create_frame(struct wl_client *c, struct wl_resource *r, uint32_t id)
{
	wl_resource_set_implementation(wl_resource_create(c, &ext_image_copy_capture_frame_v1_interface, 1, id), frame_impl, NULL, NULL);
}
static const void *const sess_impl[] = { create_frame, gone };
static void create_session(struct wl_client *c, struct wl_resource *r, uint32_t id, struct wl_resource *src, uint32_t o)
{
	sess = wl_resource_create(c, &ext_image_copy_capture_session_v1_interface, 1, id);
	wl_resource_set_implementation(sess, sess_impl, NULL, NULL);
	nframes = 0;
	size(640, 480);
}
static const void *const src_impl[] = { gone };
static void create_source(struct wl_client *c, struct wl_resource *r, uint32_t id, struct wl_resource *out)
{
	wl_resource_set_implementation(wl_resource_create(c, &ext_image_capture_source_v1_interface, 1, id), src_impl, NULL, NULL);
}
static const void *const mgr_impl[] = { create_session, nop, gone }, *const srcmgr_impl[] = { create_source, gone };
static void bind_any(struct wl_client *c, void *data, uint32_t v, uint32_t id)
{
	const struct wl_interface *i = data;
	struct wl_resource *r = wl_resource_create(c, i, (int)v, id);
	if (i == &ext_image_copy_capture_manager_v1_interface)
		wl_resource_set_implementation(r, mgr_impl, NULL, NULL);
	else if (i == &ext_output_image_capture_source_manager_v1_interface)
		wl_resource_set_implementation(r, srcmgr_impl, NULL, NULL);
	else if (i == &wl_output_interface) {
		wl_output_send_mode(r, WL_OUTPUT_MODE_CURRENT, 640, 480, 60000);
		wl_output_send_name(r, "T");
		wl_output_send_done(r);
	}
}
static void *compositor(void *d) { wl_display_run(d); return NULL; }

static const struct nx_frame *last;
static void on_frame(void *u, const struct nx_frame *f) { last = f; }

int main(void)
{
	char dir[] = "/tmp/nexus-rdp-cap-XXXXXX";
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
		                             &zwp_virtual_keyboard_manager_v1_interface, &wl_output_interface };
	for (size_t i = 0; i < sizeof(all) / sizeof(all[0]); i++)
		wl_global_create(d, all[i], all[i] == &wl_output_interface ? 4 : 1, (void *)all[i], bind_any);
	pthread_t th;
	pthread_create(&th, NULL, compositor, d);
	alarm(20);
	struct nx_wl *wl = nx_wl_connect();
	struct nx_output *out = wl ? nx_wl_wait_output(wl, "T", 2000) : NULL;
	if (!out)
		return 2;
	int bad = 0;
	for (second = 1; second >= 0; second--) {
		last = NULL;
		struct nx_capture *c = nx_capture_new(wl, out, false, false, on_frame, NULL);
		nx_capture_request(c);
		for (int i = 0; i < 200 && !last; i++)
			wl_display_roundtrip(wl->dpy);
		if (!last || last->width != 640 || !last->data)
			return 2;
		nx_capture_request(c);
		for (int i = 0; i < 50; i++)
			wl_display_roundtrip(wl->dpy);
		if (second) {
			printf("a failed frame: capture is to be made anew: %s\n", nx_capture_stopped(c) ? "ok" : "FAIL");
			bad += !nx_capture_stopped(c);
		} else {
			printf("size changed: the last frame says %dx%d, data %p\n", last->width, last->height, (void *)last->data);
			fflush(stdout);
			if (last->width == 640) /* the session would encode it again */
				printf("pixel %u\n", last->data[640 * 4 * 479]);
			printf("ok\n");
		}
		nx_capture_free(c);
	}
	return bad;
}
