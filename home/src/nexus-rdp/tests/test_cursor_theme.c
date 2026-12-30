/* unit test, no compositor: composite theme shapes over a noisy background the way the
 * compositor paints them, then check nx_ctheme_candidates + nx_ctheme_match pick the shape.
 * Usage: test-cursor-theme [size]   (theme via NX_CURSOR_THEME=Name:size or hypr config) */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "cursor_theme.h"

static const char *names[] = { "default", "pointer", "text", "crosshair", "move", "grab", "grabbing",
	"not-allowed", "help", "progress", "wait", "ew-resize", "ns-resize", "nwse-resize", "nesw-resize",
	"col-resize", "row-resize", "e-resize", "w-resize", "n-resize", "s-resize", "ne-resize", "nw-resize",
	"se-resize", "sw-resize", "all-scroll", "zoom-in", "zoom-out", "context-menu", "cell", "copy",
	"alias", "no-drop", "vertical-text" };

int main(int argc, char **argv)
{
	int sz = argc > 1 ? atoi(argv[1]) : 24;
	struct nx_ctheme *t = nx_ctheme_load();
	if (!t)
		return 77; /* no cursor theme here: skipped */
	const int fw = 320, fh = 200, stride = fw * 4;
	uint8_t *frame = malloc((size_t)stride * fh);
	int ok = 0, total = 0, ambiguous = 0;
	srand(7);
	for (int i = 0; i < (int)(sizeof(names) / sizeof(names[0])); i++) {
		/* noisy, colourful background like a real desktop */
		for (int p = 0; p < fw * fh * 4; p++)
			frame[p] = (uint8_t)(rand() & 0xff);
		const uint8_t *img = nx_ctheme_image(t, i, sz, sz);
		if (!img)
			continue;
		int hx, hy;
		nx_ctheme_hotspot(t, i, sz, sz, &hx, &hy);
		int px = 150, py = 90; /* pointer hotspot position */
		for (int y = 0; y < sz; y++)
			for (int x = 0; x < sz; x++) {
				const uint8_t *c = img + ((size_t)y * sz + x) * 4;
				uint8_t *f = frame + (size_t)(py - hy + y) * stride + (size_t)(px - hx + x) * 4;
				for (int k = 0; k < 3; k++) /* premultiplied "over" */
					f[k] = (uint8_t)(c[k] + f[k] * (255 - c[3]) / 255);
			}
		int cand[48];
		int n = nx_ctheme_candidates(t, sz, sz, hx, hy, cand, 48);
		double err;
		int got = n == 1 ? cand[0] : nx_ctheme_match(t, cand, n, sz, sz, frame, fw, fh, stride, px, py, &err);
		if (n > 1)
			ambiguous++;
		/* identical-looking shapes (aliases in the theme) count as correct */
		bool same = got >= 0 && !memcmp(nx_ctheme_image(t, got, sz, sz), img, (size_t)sz * sz * 4);
		printf("%-14s hot %2d,%2d  candidates %2d -> %-14s %s\n", names[i], hx, hy, n,
		       got >= 0 ? nx_ctheme_shape(t, got) : "NONE", same ? "ok" : "WRONG");
		total++;
		ok += same;
	}
	/* hidden pointer: plain background must match nothing */
	for (int p = 0; p < fw * fh * 4; p++)
		frame[p] = (uint8_t)(rand() & 0xff);
	int cand[48];
	int n = nx_ctheme_candidates(t, sz, sz, 12 * sz / 24, 12 * sz / 24, cand, 48);
	double err;
	int hid = nx_ctheme_match(t, cand, n, sz, sz, frame, fw, fh, stride, 150, 90, &err);
	printf("hidden pointer -> %s (err %.1f)\n", hid < 0 ? "none (correct)" : nx_ctheme_shape(t, hid), err);
	printf("%d/%d shapes identified (%d needed pixel matching), hidden %s\n", ok, total, ambiguous,
	       hid < 0 ? "ok" : "WRONG");
	nx_ctheme_free(t);
	return (ok == total && hid < 0) ? 0 : 1;
}
