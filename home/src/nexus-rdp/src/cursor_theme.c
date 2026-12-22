/* nexus-rdp: theme cursor identification (see cursor_theme.h) */
#include <glob.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <X11/Xcursor/Xcursor.h>
#include "common.h"
#include "cursor_theme.h"

/* CSS / cursor-shape-v1 names (what wp_cursor_shape maps to), most common first */
static const char *shapes[] = {
	"default", "pointer", "text", "crosshair", "move", "grab", "grabbing", "not-allowed", "help",
	"progress", "wait", "ew-resize", "ns-resize", "nwse-resize", "nesw-resize", "col-resize",
	"row-resize", "e-resize", "w-resize", "n-resize", "s-resize", "ne-resize", "nw-resize",
	"se-resize", "sw-resize", "all-scroll", "zoom-in", "zoom-out", "context-menu", "cell", "copy",
	"alias", "no-drop", "vertical-text", NULL,
};
#define NSHAPES (sizeof(shapes) / sizeof(shapes[0]) - 1)
#define NCACHE 4

struct img {
	int w, h, hx, hy;
	uint8_t *argb; /* premultiplied BGRA */
};
struct nx_ctheme {
	char name[128];
	int size;
	int cache_w[NCACHE];
	struct img *cache[NCACHE]; /* [NSHAPES] per scaled size */
	int next;
};

static void find_theme(char *name, size_t n, int *size)
{
	snprintf(name, n, "%s", "default");
	*size = 24;
	const char *e = getenv("XCURSOR_THEME");
	if (e && *e)
		snprintf(name, n, "%s", e);
	if ((e = getenv("XCURSOR_SIZE")) && atoi(e) > 0)
		*size = atoi(e);
	/* Hyprland config: hl.exec_cmd("hyprctl setcursor <theme> <size>") */
	glob_t g;
	char pat[512];
	snprintf(pat, sizeof(pat), "%s/.config/hypr/*/*.lua", getenv("HOME") ? getenv("HOME") : "");
	if (glob(pat, 0, NULL, &g) == 0) {
		for (size_t i = 0; i < g.gl_pathc; i++) {
			FILE *f = fopen(g.gl_pathv[i], "r");
			char line[512], t[128];
			int sz;
			while (f && fgets(line, sizeof(line), f)) {
				char *p = strstr(line, "setcursor ");
				if (p && !strstr(line, "--") && sscanf(p, "setcursor %127s %d", t, &sz) == 2) {
					snprintf(name, n, "%s", t);
					*size = sz;
				}
			}
			if (f)
				fclose(f);
		}
		globfree(&g);
	}
	if ((e = getenv("NX_CURSOR_THEME")) && *e) /* "Name:size" override */
		sscanf(e, "%127[^:]:%d", name, size);
}

struct nx_ctheme *nx_ctheme_load(void)
{
	struct nx_ctheme *t = calloc(1, sizeof(*t));
	find_theme(t->name, sizeof(t->name), &t->size);
	XcursorImages *im = XcursorLibraryLoadImages("default", t->name, t->size);
	if (!im) {
		NX_ERR("cursor theme %s not found", t->name);
		free(t);
		return NULL;
	}
	XcursorImagesDestroy(im);
	NX_LOG("cursor: theme %s size %d (shapes identified by hotspot + pixels)", t->name, t->size);
	return t;
}

void nx_ctheme_free(struct nx_ctheme *t)
{
	if (!t)
		return;
	for (int c = 0; c < NCACHE; c++)
		if (t->cache[c]) {
			for (size_t i = 0; i < NSHAPES; i++)
				free(t->cache[c][i].argb);
			free(t->cache[c]);
		}
	free(t);
}

const char *nx_ctheme_name(const struct nx_ctheme *t) { return t->name; }
const char *nx_ctheme_shape(const struct nx_ctheme *t, int idx) { return shapes[idx]; }

/* all shapes scaled (nearest) to w x h, cached for a few sizes */
static struct img *set_for(struct nx_ctheme *t, int w, int h)
{
	for (int c = 0; c < NCACHE; c++)
		if (t->cache[c] && t->cache_w[c] == w * 10000 + h)
			return t->cache[c];
	int c = t->next++ % NCACHE;
	if (t->cache[c]) {
		for (size_t i = 0; i < NSHAPES; i++)
			free(t->cache[c][i].argb);
		free(t->cache[c]);
	}
	struct img *set = calloc(NSHAPES, sizeof(*set));
	for (size_t i = 0; i < NSHAPES; i++) {
		XcursorImages *im = XcursorLibraryLoadImages(shapes[i], t->name, w);
		if (!im || im->nimage < 1)
			continue;
		XcursorImage *x = im->images[0];
		struct img *o = &set[i];
		o->w = w;
		o->h = h;
		o->hx = (int)((x->xhot * (double)w) / x->width + 0.5);
		o->hy = (int)((x->yhot * (double)h) / x->height + 0.5);
		o->argb = malloc((size_t)w * h * 4);
		for (int yy = 0; yy < h; yy++)
			for (int xx = 0; xx < w; xx++) {
				int sx = xx * (int)x->width / w, sy = yy * (int)x->height / h;
				uint32_t p = x->pixels[sy * x->width + sx]; /* ARGB premultiplied */
				uint8_t *d = o->argb + ((size_t)yy * w + xx) * 4;
				d[0] = p & 0xff;
				d[1] = (p >> 8) & 0xff;
				d[2] = (p >> 16) & 0xff;
				d[3] = p >> 24;
			}
		XcursorImagesDestroy(im);
	}
	t->cache[c] = set;
	t->cache_w[c] = w * 10000 + h;
	return set;
}

int nx_ctheme_candidates(struct nx_ctheme *t, int w, int h, int hx, int hy, int *idx, int max)
{
	struct img *set = set_for(t, w, h);
	int n = 0;
	for (size_t i = 0; i < NSHAPES && n < max; i++)
		if (set[i].argb && abs(set[i].hx - hx) <= 1 && abs(set[i].hy - hy) <= 1)
			idx[n++] = (int)i;
	return n;
}

const uint8_t *nx_ctheme_image(struct nx_ctheme *t, int idx, int w, int h)
{
	struct img *set = set_for(t, w, h);
	return set[idx].argb;
}

void nx_ctheme_hotspot(struct nx_ctheme *t, int idx, int w, int h, int *hx, int *hy)
{
	struct img *set = set_for(t, w, h);
	*hx = set[idx].hx;
	*hy = set[idx].hy;
}

int nx_ctheme_match(struct nx_ctheme *t, const int *cand, int n, int w, int h, const uint8_t *frame,
                    int fw, int fh, int stride, int px, int py, double *err_out)
{
	struct img *set = set_for(t, w, h);
	int best = -1;
	double best_err = 1e9;
	int all[NSHAPES];
	if (n == 0) {
		for (size_t i = 0; i < NSHAPES; i++)
			all[i] = (int)i;
		cand = all;
		n = (int)NSHAPES;
	}
	for (int k = 0; k < n; k++) {
		const struct img *o = &set[cand[k]];
		if (!o->argb)
			continue;
		int x0 = px - o->hx, y0 = py - o->hy;
		double err = 0;
		int cnt = 0;
		for (int yy = 0; yy < h; yy++)
			for (int xx = 0; xx < w; xx++) {
				const uint8_t *c = o->argb + ((size_t)yy * w + xx) * 4;
				if (c[3] != 255)
					continue; /* only fully opaque cursor pixels are background-independent */
				int fx = x0 + xx, fy = y0 + yy;
				if (fx < 0 || fy < 0 || fx >= fw || fy >= fh)
					continue;
				const uint8_t *f = frame + (size_t)fy * stride + (size_t)fx * 4;
				err += abs(f[0] - c[0]) + abs(f[1] - c[1]) + abs(f[2] - c[2]);
				cnt++;
			}
		if (cnt < 8)
			continue;
		err /= cnt * 3.0;
		if (err < best_err) {
			best_err = err;
			best = cand[k];
		}
	}
	if (err_out)
		*err_out = best_err;
	return best_err < 24.0 ? best : -1; /* mean |error| per channel */
}
