/* inject RDP scancodes like the server does: test-keys "e5b+ 58+ 58- e5b-" (e = extended, +down -up) */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <freerdp/input.h>
#include <wayland-client.h>
#include "input.h"
#include "wl.h"
int main(int argc, char **argv)
{
	struct nx_wl *wl = nx_wl_connect();
	struct nx_input *in = nx_input_new(wl, "us", "");
	wl_display_roundtrip(wl->dpy);
	usleep(200000);
	for (int i = 1; i < argc; i++) {
		const char *a = argv[i];
		bool ext = a[0] == 'e';
		if (ext)
			a++;
		unsigned code = (unsigned)strtoul(a, NULL, 16);
		bool up = strchr(a, '-') != NULL;
		nx_input_key(in, (uint16_t)((ext ? KBD_FLAGS_EXTENDED : 0) | (up ? KBD_FLAGS_RELEASE : KBD_FLAGS_DOWN)), (uint8_t)code);
		wl_display_roundtrip(wl->dpy);
		usleep(30000);
	}
	usleep(200000);
	return 0;
}
