/* inject RDP wheel events exactly as the server does, on output argv[1]:
 * test-wheel OUTPUT up|down|left|right [n] */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <freerdp/input.h>
#include "input.h"
#include "wl.h"
#include <wayland-client.h>
#include <unistd.h>
int main(int argc, char **argv)
{
	if (argc < 3)
		return 1;
	if (getenv("NX_SCROLL_INVERT"))
		nx_input_set_scroll_invert(true);
	struct nx_wl *wl = nx_wl_connect();
	struct nx_output *o = nx_wl_wait_output(wl, argv[1], 2000);
	if (!o)
		return 2;
	struct nx_input *in = nx_input_new(wl, "us", "");
	struct nx_rect r = { 0, 0, o->width, o->height };
	nx_input_set_outputs(in, 1, &o, &r);
	nx_input_mouse(in, PTR_FLAGS_MOVE, (uint16_t)(o->width / 2), (uint16_t)(o->height / 2));
	wl_display_roundtrip(wl->dpy);
	int n = argc > 3 ? atoi(argv[3]) : 1;
	int rot = argc > 4 ? atoi(argv[4]) : 120; /* rotation per event (Windows touchpads send < 120) */
	for (int i = 0; i < n; i++) {
		uint16_t f;
		if (!strcmp(argv[2], "up")) f = PTR_FLAGS_WHEEL | (uint16_t)rot;
		else if (!strcmp(argv[2], "down")) f = PTR_FLAGS_WHEEL | PTR_FLAGS_WHEEL_NEGATIVE | (uint16_t)(0x200 - rot);
		else if (!strcmp(argv[2], "right")) f = PTR_FLAGS_HWHEEL | (uint16_t)rot;
		else f = PTR_FLAGS_HWHEEL | PTR_FLAGS_WHEEL_NEGATIVE | (uint16_t)(0x200 - rot);
		nx_input_mouse(in, f, 0, 0);
		wl_display_roundtrip(wl->dpy);
		usleep(100000);
	}
	wl_display_roundtrip(wl->dpy);
	return 0;
}
