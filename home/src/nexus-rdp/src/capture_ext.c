/* nexus-rdp: capture via ext-image-copy-capture-v1 (damage-driven, shm path).
 * The compositor only completes a frame when the output has new damage, so an
 * idle desktop costs nothing. */
#define _GNU_SOURCE
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include "capture.h"
#include "wl.h"
#include "ext-image-copy-capture-v1-client-protocol.h"
#include "ext-image-capture-source-v1-client-protocol.h"
#include "linux-dmabuf-v1-client-protocol.h"
#include <fcntl.h>
#include <gbm.h>
#include <drm_fourcc.h>

struct nx_capture {
	struct nx_wl *wl;
	struct ext_image_capture_source_v1 *src;
	struct ext_image_copy_capture_session_v1 *sess;
	struct ext_image_copy_capture_frame_v1 *frame;
	uint32_t w, h, shm_fmt;
	bool fmt_ok, constraints_done, want, stopped;
	bool failed; /* no frame will come until the capture is made anew */
	/* shm buffer */
	int fd;
	uint8_t *data;
	size_t size;
	int stride;
	uint32_t buf_w, buf_h;
	struct wl_buffer *buf;
	/* dmabuf path */
	bool allow_dmabuf, dmabuf_ok, dmabuf_failed;
	int dmabuf_rejects;
	bool burst_open;
	uint64_t mods[64];
	int nmods;
	int drm_fd;
	struct gbm_device *gbm;
	struct gbm_bo *bo;
	int bo_fd;
	uint32_t bo_offset, bo_pitch;
	uint64_t bo_mod;
	/* current frame */
	struct nx_frame f;
	bool dmg_overflow;
	nx_capture_cb cb;
	void *user;
	bool want_alpha; /* cursor: prefer ARGB8888 */
};

static void free_buffer(struct nx_capture *c)
{
	if (c->buf)
		wl_buffer_destroy(c->buf);
	if (c->bo)
		gbm_bo_destroy(c->bo);
	if (c->bo_fd >= 0)
		close(c->bo_fd);
	c->bo = NULL;
	c->bo_fd = -1;
	if (c->data)
		munmap(c->data, c->size);
	if (c->fd >= 0)
		close(c->fd);
	c->buf = NULL;
	c->data = NULL;
	c->fd = -1;
	/* the session keeps a pointer to the last frame: its pixels are gone */
	c->f.data = NULL;
	c->f.dmabuf_fd = -1;
	c->f.width = c->f.height = 0;
}

static bool alloc_dmabuf(struct nx_capture *c)
{
	if (!c->gbm) {
		c->drm_fd = open("/dev/dri/renderD128", O_RDWR | O_CLOEXEC);
		if (c->drm_fd < 0 || !(c->gbm = gbm_create_device(c->drm_fd)))
			return false;
	}
	/* LINEAR imports everywhere (VAAPI VPP reads it fine); else take what is offered */
	uint64_t mod = c->mods[0];
	for (int i = 0; i < c->nmods; i++)
		if (c->mods[i] == DRM_FORMAT_MOD_LINEAR)
			mod = DRM_FORMAT_MOD_LINEAR;
	c->bo = gbm_bo_create_with_modifiers2(c->gbm, c->w, c->h, DRM_FORMAT_XRGB8888, &mod, 1,
	                                      GBM_BO_USE_RENDERING);
	if (!c->bo)
		return false;
	c->bo_fd = gbm_bo_get_fd(c->bo);
	c->bo_offset = gbm_bo_get_offset(c->bo, 0);
	c->bo_pitch = gbm_bo_get_stride_for_plane(c->bo, 0);
	c->bo_mod = gbm_bo_get_modifier(c->bo);
	struct zwp_linux_buffer_params_v1 *params = zwp_linux_dmabuf_v1_create_params(c->wl->dmabuf);
	zwp_linux_buffer_params_v1_add(params, c->bo_fd, 0, c->bo_offset, c->bo_pitch,
	                               (uint32_t)(c->bo_mod >> 32), (uint32_t)(c->bo_mod & 0xffffffff));
	c->buf = zwp_linux_buffer_params_v1_create_immed(params, (int32_t)c->w, (int32_t)c->h,
	                                                 DRM_FORMAT_XRGB8888, 0);
	zwp_linux_buffer_params_v1_destroy(params);
	c->buf_w = c->w;
	c->buf_h = c->h;
	c->size = (size_t)c->bo_pitch * c->h;
	NX_LOG("capture buffer %ux%u dmabuf XRGB8888 modifier 0x%llx pitch %u", c->w, c->h,
	       (unsigned long long)c->bo_mod, c->bo_pitch);
	return true;
}

static bool alloc_buffer(struct nx_capture *c)
{
	free_buffer(c);
	if (c->dmabuf_ok && !c->dmabuf_failed) {
		if (alloc_dmabuf(c))
			return true;
		NX_LOG("dmabuf allocation failed, using shm");
		free_buffer(c);
		c->dmabuf_failed = true;
	}
	c->stride = (int)c->w * 4;
	c->size = (size_t)c->stride * c->h;
	c->fd = memfd_create("nexus-rdp-shm", MFD_CLOEXEC);
	if (c->fd < 0 || ftruncate(c->fd, (off_t)c->size) < 0)
		return false;
	c->data = mmap(NULL, c->size, PROT_READ | PROT_WRITE, MAP_SHARED, c->fd, 0);
	if (c->data == MAP_FAILED) {
		c->data = NULL;
		return false;
	}
	struct wl_shm_pool *pool = wl_shm_create_pool(c->wl->shm, c->fd, (int32_t)c->size);
	c->buf = wl_shm_pool_create_buffer(pool, 0, (int32_t)c->w, (int32_t)c->h, c->stride, c->shm_fmt);
	wl_shm_pool_destroy(pool);
	c->buf_w = c->w;
	c->buf_h = c->h;
	NX_LOG("capture buffer %ux%u fmt 0x%x", c->w, c->h, c->shm_fmt);
	return true;
}

static void start_frame(struct nx_capture *c);

/* ---- frame events ---- */
static void fr_transform(void *d, struct ext_image_copy_capture_frame_v1 *f, uint32_t t) {}
static void fr_damage(void *d, struct ext_image_copy_capture_frame_v1 *f, int32_t x, int32_t y,
                      int32_t w, int32_t h)
{
	struct nx_capture *c = d;
	if (c->f.ndamage < NX_MAX_DAMAGE)
		c->f.damage[c->f.ndamage++] = (struct nx_rect){ x, y, w, h };
	else
		c->dmg_overflow = true;
}
static void fr_present(void *d, struct ext_image_copy_capture_frame_v1 *f, uint32_t hi, uint32_t lo,
                       uint32_t ns)
{
	/* presentation time is CLOCK_MONOTONIC in Hyprland */
	struct nx_capture *c = d;
	c->f.t_present_us = ((((uint64_t)hi << 32) | lo) * 1000000ull) + ns / 1000;
}
static void fr_ready(void *d, struct ext_image_copy_capture_frame_v1 *f)
{
	struct nx_capture *c = d;
	ext_image_copy_capture_frame_v1_destroy(f);
	c->frame = NULL;
	c->dmabuf_rejects = 0;
	c->f.data = c->bo ? NULL : c->data;
	c->f.dmabuf_fd = c->bo ? c->bo_fd : -1;
	c->f.drm_format = DRM_FORMAT_XRGB8888;
	c->f.modifier = c->bo_mod;
	c->f.offset = c->bo_offset;
	c->f.pitch = c->bo_pitch;
	c->f.dmabuf_size = c->size;
	c->f.width = (int)c->buf_w;
	c->f.height = (int)c->buf_h;
	c->f.stride = c->stride;
	c->f.t_ready_us = nx_now_us();
	if (c->dmg_overflow)
		c->f.ndamage = 0; /* treat as full */
	c->cb(c->user, &c->f);
}
static void fr_failed(void *d, struct ext_image_copy_capture_frame_v1 *f, uint32_t reason)
{
	struct nx_capture *c = d;
	ext_image_copy_capture_frame_v1_destroy(f);
	c->frame = NULL;
	if (reason == EXT_IMAGE_COPY_CAPTURE_FRAME_V1_FAILURE_REASON_STOPPED) {
		c->stopped = true;
		NX_ERR("capture stopped by compositor");
		return;
	}
	/* buffer constraints changed: wait for session.done, it restarts the frame */
	if (reason == EXT_IMAGE_COPY_CAPTURE_FRAME_V1_FAILURE_REASON_BUFFER_CONSTRAINTS) {
		/* usually the output changed (size/format): new constraints + done follow and
		 * se_done re-arms. Only give up on dmabuf after repeated rejections. */
		if (c->bo && ++c->dmabuf_rejects >= 3) {
			NX_LOG("dmabuf repeatedly rejected by compositor, using shm");
			c->dmabuf_failed = true;
		}
		free_buffer(c);
		c->want = true;
		if (c->constraints_done)
			start_frame(c);
		return;
	}
	NX_LOG("capture frame failed (reason %u)", reason);
	if (c->want)
		start_frame(c);
	else
		c->failed = true;
}
static const struct ext_image_copy_capture_frame_v1_listener fr_listener = {
	.transform = fr_transform, .damage = fr_damage, .presentation_time = fr_present,
	.ready = fr_ready, .failed = fr_failed,
};

static void start_frame(struct nx_capture *c)
{
	if (c->frame || c->stopped || !c->constraints_done || (!c->fmt_ok && !c->dmabuf_ok))
		return;
	if (!c->buf || c->buf_w != c->w || c->buf_h != c->h)
		if (!alloc_buffer(c))
			return;
	c->want = false;
	c->f.ndamage = 0;
	c->f.t_present_us = 0;
	c->dmg_overflow = false;
	c->frame = ext_image_copy_capture_session_v1_create_frame(c->sess);
	ext_image_copy_capture_frame_v1_add_listener(c->frame, &fr_listener, c);
	ext_image_copy_capture_frame_v1_attach_buffer(c->frame, c->buf);
	/* we never touch the buffer, but a full damage keeps the protocol simple */
	ext_image_copy_capture_frame_v1_damage_buffer(c->frame, 0, 0, (int32_t)c->w, (int32_t)c->h);
	ext_image_copy_capture_frame_v1_capture(c->frame);
	wl_display_flush(c->wl->dpy);
}

/* ---- session events ---- */
/* the first constraint event after a `done` starts a fresh set */
static void burst(struct nx_capture *c)
{
	if (c->burst_open)
		return;
	c->burst_open = true;
	c->constraints_done = false;
	c->fmt_ok = false;
	c->dmabuf_ok = false;
	c->nmods = 0;
}

static void se_size(void *d, struct ext_image_copy_capture_session_v1 *s, uint32_t w, uint32_t h)
{
	struct nx_capture *c = d;
	burst(c);
	c->w = w;
	c->h = h;
}
static void se_shm(void *d, struct ext_image_copy_capture_session_v1 *s, uint32_t fmt)
{
	struct nx_capture *c = d;
	burst(c);
	uint32_t best = c->want_alpha ? WL_SHM_FORMAT_ARGB8888 : WL_SHM_FORMAT_XRGB8888;
	uint32_t alt = c->want_alpha ? WL_SHM_FORMAT_XRGB8888 : WL_SHM_FORMAT_ARGB8888;
	if (fmt == best || (fmt == alt && !c->fmt_ok)) {
		c->shm_fmt = fmt;
		c->fmt_ok = true;
	}
}
static void se_dev(void *d, struct ext_image_copy_capture_session_v1 *s, struct wl_array *dev) {}
static void se_dmabuf(void *d, struct ext_image_copy_capture_session_v1 *s, uint32_t fmt,
                      struct wl_array *mods)
{
	struct nx_capture *c = d;
	burst(c);
	if (fmt != DRM_FORMAT_XRGB8888 || !c->allow_dmabuf || !c->wl->dmabuf)
		return;
	c->nmods = 0;
	uint64_t *m;
	wl_array_for_each(m, mods)
	{
		if (c->nmods < 64)
			c->mods[c->nmods++] = *m;
	}
	c->dmabuf_ok = c->nmods > 0;
}
static void se_done(void *d, struct ext_image_copy_capture_session_v1 *s)
{
	struct nx_capture *c = d;
	c->burst_open = false;
	c->constraints_done = true;
	if (!c->fmt_ok && !c->dmabuf_ok)
		NX_ERR("no usable buffer format offered");
	if (c->want)
		start_frame(c);
}
static void se_stopped(void *d, struct ext_image_copy_capture_session_v1 *s)
{
	struct nx_capture *c = d;
	c->stopped = true;
	NX_LOG("capture session stopped");
}
static const struct ext_image_copy_capture_session_v1_listener se_listener = {
	.buffer_size = se_size, .shm_format = se_shm, .dmabuf_device = se_dev,
	.dmabuf_format = se_dmabuf, .done = se_done, .stopped = se_stopped,
};

struct nx_capture *nx_capture_new(struct nx_wl *wl, struct nx_output *out, bool paint_cursor,
                                  bool allow_dmabuf, nx_capture_cb cb, void *user)
{
	struct nx_capture *c = calloc(1, sizeof(*c));
	c->wl = wl;
	c->fd = -1;
	c->bo_fd = -1;
	c->drm_fd = -1;
	c->allow_dmabuf = allow_dmabuf;
	c->cb = cb;
	c->user = user;
	c->src = ext_output_image_capture_source_manager_v1_create_source(wl->src_mgr, out->wl);
	c->sess = ext_image_copy_capture_manager_v1_create_session(
	    wl->copy_mgr, c->src,
	    paint_cursor ? EXT_IMAGE_COPY_CAPTURE_MANAGER_V1_OPTIONS_PAINT_CURSORS : 0);
	ext_image_copy_capture_session_v1_add_listener(c->sess, &se_listener, c);

	wl_display_flush(wl->dpy);
	return c;
}

void nx_capture_request(struct nx_capture *c)
{
	c->want = true;
	start_frame(c);
}

bool nx_capture_stopped(const struct nx_capture *c) { return c && (c->stopped || c->failed); }

void nx_capture_free(struct nx_capture *c)
{
	if (!c)
		return;
	if (c->frame)
		ext_image_copy_capture_frame_v1_destroy(c->frame);
	if (c->sess)
		ext_image_copy_capture_session_v1_destroy(c->sess);
	if (c->src)
		ext_image_capture_source_v1_destroy(c->src);
	free_buffer(c);
	if (c->gbm)
		gbm_device_destroy(c->gbm);
	if (c->drm_fd >= 0)
		close(c->drm_fd);
	wl_display_flush(c->wl->dpy);
	free(c);
}

/* ---------------- cursor ---------------- */
struct nx_cursor {
	struct nx_wl *wl;
	struct ext_image_capture_source_v1 *src;
	struct wl_pointer *ptr;
	struct ext_image_copy_capture_cursor_session_v1 *csess;
	struct nx_capture *cap; /* image stream (shm) */
	int hot_x, hot_y;
	int pos_x, pos_y;
	struct nx_cursor_cbs cbs;
	void *user;
};

static void cur_frame(void *user, const struct nx_frame *f)
{
	struct nx_cursor *c = user;
	struct nx_cursor_img img = { f->data, f->width, f->height, c->hot_x, c->hot_y };
	if (f->data && f->stride == f->width * 4)
		c->cbs.image(c->user, &img);
	nx_capture_request(c->cap);
}
static void cs_enter(void *d, struct ext_image_copy_capture_cursor_session_v1 *s)
{
	struct nx_cursor *c = d;
	c->cbs.visible(c->user, true);
}
static void cs_leave(void *d, struct ext_image_copy_capture_cursor_session_v1 *s)
{
	struct nx_cursor *c = d;
	c->cbs.visible(c->user, false);
}
static void cs_pos(void *d, struct ext_image_copy_capture_cursor_session_v1 *s, int32_t x, int32_t y)
{
	struct nx_cursor *c = d;
	c->pos_x = x;
	c->pos_y = y;
}
void nx_cursor_pos(const struct nx_cursor *c, int *x, int *y)
{
	*x = c->pos_x;
	*y = c->pos_y;
}
static void cs_hot(void *d, struct ext_image_copy_capture_cursor_session_v1 *s, int32_t x, int32_t y)
{
	struct nx_cursor *c = d;
	c->hot_x = x;
	c->hot_y = y;
}
static const struct ext_image_copy_capture_cursor_session_v1_listener cs_listener = {
	.enter = cs_enter, .leave = cs_leave, .position = cs_pos, .hotspot = cs_hot,
};

struct nx_cursor *nx_cursor_new(struct nx_wl *wl, struct nx_output *out,
                                const struct nx_cursor_cbs *cbs, void *user)
{
	struct nx_cursor *c = calloc(1, sizeof(*c));
	c->wl = wl;
	c->cbs = *cbs;
	c->user = user;
	c->src = ext_output_image_capture_source_manager_v1_create_source(wl->src_mgr, out->wl);
	c->ptr = wl_seat_get_pointer(wl->seat);
	c->csess = ext_image_copy_capture_manager_v1_create_pointer_cursor_session(wl->copy_mgr, c->src, c->ptr);
	ext_image_copy_capture_cursor_session_v1_add_listener(c->csess, &cs_listener, c);

	struct nx_capture *cap = calloc(1, sizeof(*cap));
	cap->wl = wl;
	cap->fd = -1;
	cap->bo_fd = -1;
	cap->drm_fd = -1;
	cap->cb = cur_frame;
	cap->want_alpha = true;
	cap->user = c;
	cap->sess = ext_image_copy_capture_cursor_session_v1_get_capture_session(c->csess);
	ext_image_copy_capture_session_v1_add_listener(cap->sess, &se_listener, cap);
	c->cap = cap;
	nx_capture_request(cap);
	wl_display_flush(wl->dpy);
	return c;
}

void nx_cursor_free(struct nx_cursor *c)
{
	if (!c)
		return;
	nx_capture_free(c->cap); /* cap->src is NULL: source owned here */
	ext_image_copy_capture_cursor_session_v1_destroy(c->csess);
	ext_image_capture_source_v1_destroy(c->src);
	wl_pointer_release(c->ptr);
	wl_display_flush(c->wl->dpy);
	free(c);
}
