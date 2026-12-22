/* nexus-rdp: identify the compositor's own (cursor-shape protocol / theme) cursor.
 * Hyprland's cursor capture only returns pixels for client-surface cursors; cursors it draws
 * itself from the theme (what wp_cursor_shape clients get, i.e. most apps) come back fully
 * transparent with just size + hotspot. We load the same XCursor theme, narrow the shape
 * down by size + hotspot, and when several shapes share a hotspot (text, move, resize...)
 * compare their opaque pixels with one cursor-painted capture of the area. */
#pragma once
#include <stdbool.h>
#include <stdint.h>

#define NX_CTHEME_MAX_CAND 48

struct nx_ctheme;
struct nx_ctheme *nx_ctheme_load(void); /* theme from runtime config / Hyprland config / env */
void nx_ctheme_free(struct nx_ctheme *t);
const char *nx_ctheme_name(const struct nx_ctheme *t);
/* shapes whose image at size w x h has the hotspot hx,hy; returns count */
int nx_ctheme_candidates(struct nx_ctheme *t, int w, int h, int hx, int hy, int *idx, int max);
/* premultiplied BGRA w*h*4 for shape idx at w x h (owned by the theme cache) */
const uint8_t *nx_ctheme_image(struct nx_ctheme *t, int idx, int w, int h);
const char *nx_ctheme_shape(const struct nx_ctheme *t, int idx);
/* best candidate for a painted capture (BGRX frame fw x fh) with the pointer hotspot at
 * px,py (each candidate placed by its own hotspot); -1 if nothing matches (cursor hidden).
 * n == 0: try every shape. */
int nx_ctheme_match(struct nx_ctheme *t, const int *cand, int n, int w, int h, const uint8_t *frame,
                    int fw, int fh, int stride, int px, int py, double *err_out);
void nx_ctheme_hotspot(struct nx_ctheme *t, int idx, int w, int h, int *hx, int *hy);
