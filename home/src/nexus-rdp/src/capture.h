/* nexus-rdp: screen capture interface (one session per output).
 * Implementations: capture_ext.c (ext-image-copy-capture-v1, damage-driven).
 * Planned: dmabuf zero-copy path, wlr-screencopy fallback, portal/pipewire. */
#pragma once
#include "common.h"

struct nx_wl;
struct nx_output;

struct nx_frame {
	const uint8_t *data; /* BGRX (wl_shm XRGB8888); NULL for dmabuf frames */
	/* dmabuf frame (zero-copy): single plane */
	int dmabuf_fd;
	uint32_t drm_format;
	uint64_t modifier;
	uint32_t offset, pitch;
	size_t dmabuf_size;
	int width, height, stride;
	int ndamage; /* 0 = full frame */
	struct nx_rect damage[NX_MAX_DAMAGE];
	uint64_t t_ready_us;   /* when the copy finished (CLOCK_MONOTONIC) */
	uint64_t t_present_us; /* compositor presentation time, 0 if unknown */
};

typedef void (*nx_capture_cb)(void *user, const struct nx_frame *f);

struct nx_capture;
struct nx_capture *nx_capture_new(struct nx_wl *wl, struct nx_output *out, bool paint_cursor,
                                  bool allow_dmabuf, nx_capture_cb cb, void *user);
/* ask for the next frame; the compositor answers once there is new damage */
void nx_capture_request(struct nx_capture *c);
void nx_capture_free(struct nx_capture *c);
/* the compositor ended the capture session (output gone or reconfigured): recreate it */
bool nx_capture_stopped(const struct nx_capture *c);

/* ---- cursor capture (ext_image_copy_capture_cursor_session_v1) ----
 * Delivers the cursor image (ARGB, premultiplied) only when it changes, plus enter/leave
 * of the captured output, so the client can draw a native cursor. */
struct nx_cursor_img {
	const uint8_t *argb; /* w*h*4, stride w*4, B,G,R,A in memory */
	int w, h, hot_x, hot_y;
};
struct nx_cursor_cbs {
	void (*image)(void *user, const struct nx_cursor_img *img);
	void (*visible)(void *user, bool inside); /* cursor entered/left this output */
};
struct nx_cursor;
struct nx_cursor *nx_cursor_new(struct nx_wl *wl, struct nx_output *out,
                                const struct nx_cursor_cbs *cbs, void *user);
void nx_cursor_free(struct nx_cursor *c);
/* last cursor position on the output (buffer pixels, as reported by the compositor) */
void nx_cursor_pos(const struct nx_cursor *c, int *x, int *y);
