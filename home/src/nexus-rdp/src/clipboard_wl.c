/* nexus-rdp: Wayland clipboard via ext-data-control-v1 (works without focus, headless) */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include "clipboard.h"
#include "wl.h"
#include "ext-data-control-v1-client-protocol.h"

#define MAX_MIMES 64

struct offer {
	struct ext_data_control_offer_v1 *o;
	char *mimes[MAX_MIMES];
	int n;
};

struct nx_wlclip {
	struct nx_wl *wl;
	struct ext_data_control_device_v1 *dev;
	struct offer *pending; /* offer being described (before selection event) */
	struct offer *sel;     /* current selection */
	struct ext_data_control_source_v1 *src;
	struct nx_wlclip_cbs cbs;
	void *user;
};

static void offer_free(struct offer *of)
{
	if (!of)
		return;
	for (int i = 0; i < of->n; i++)
		free(of->mimes[i]);
	if (of->o)
		ext_data_control_offer_v1_destroy(of->o);
	free(of);
}

static void of_offer(void *d, struct ext_data_control_offer_v1 *o, const char *mime)
{
	struct offer *of = d;
	if (of->n < MAX_MIMES)
		of->mimes[of->n++] = strdup(mime);
}
static const struct ext_data_control_offer_v1_listener of_listener = { of_offer };

static void dev_offer(void *d, struct ext_data_control_device_v1 *dev, struct ext_data_control_offer_v1 *o)
{
	struct nx_wlclip *c = d;
	struct offer *of = calloc(1, sizeof(*of));
	of->o = o;
	ext_data_control_offer_v1_add_listener(o, &of_listener, of);
	if (c->pending)
		offer_free(c->pending);
	c->pending = of;
}

static void dev_selection(void *d, struct ext_data_control_device_v1 *dev, struct ext_data_control_offer_v1 *o)
{
	struct nx_wlclip *c = d;
	offer_free(c->sel);
	c->sel = NULL;
	if (o && c->pending && c->pending->o == o) {
		c->sel = c->pending;
		c->pending = NULL;
	} else if (o) {
		ext_data_control_offer_v1_destroy(o);
	}
	if (!c->sel) {
		c->cbs.selection(c->user, NULL, 0);
		return;
	}
	if (nx_wlclip_has(c, NX_CLIP_MARKER))
		return; /* our own source echoing back */
	c->cbs.selection(c->user, (const char *const *)c->sel->mimes, c->sel->n);
}

static void dev_finished(void *d, struct ext_data_control_device_v1 *dev) {}
static void dev_primary(void *d, struct ext_data_control_device_v1 *dev, struct ext_data_control_offer_v1 *o)
{
	struct nx_wlclip *c = d;
	if (o && c->pending && c->pending->o == o) {
		offer_free(c->pending);
		c->pending = NULL;
	} else if (o)
		ext_data_control_offer_v1_destroy(o);
}
static const struct ext_data_control_device_v1_listener dev_listener = {
	.data_offer = dev_offer, .selection = dev_selection, .finished = dev_finished,
	.primary_selection = dev_primary,
};

struct nx_wlclip *nx_wlclip_new(struct nx_wl *wl, const struct nx_wlclip_cbs *cbs, void *user)
{
	if (!wl->dc_mgr)
		return NULL;
	struct nx_wlclip *c = calloc(1, sizeof(*c));
	c->wl = wl;
	c->cbs = *cbs;
	c->user = user;
	c->dev = ext_data_control_manager_v1_get_data_device(wl->dc_mgr, wl->seat);
	ext_data_control_device_v1_add_listener(c->dev, &dev_listener, c);
	wl_display_flush(wl->dpy);
	return c;
}

void nx_wlclip_free(struct nx_wlclip *c)
{
	if (!c)
		return;
	if (c->src)
		ext_data_control_source_v1_destroy(c->src);
	offer_free(c->sel);
	offer_free(c->pending);
	ext_data_control_device_v1_destroy(c->dev);
	wl_display_flush(c->wl->dpy);
	free(c);
}

bool nx_wlclip_has(struct nx_wlclip *c, const char *mime)
{
	if (!c || !c->sel)
		return false;
	for (int i = 0; i < c->sel->n; i++)
		if (!strcmp(c->sel->mimes[i], mime))
			return true;
	return false;
}

int nx_wlclip_receive(struct nx_wlclip *c, const char *mime, uint8_t **data, size_t *len, int timeout_ms)
{
	*data = NULL;
	*len = 0;
	if (!c->sel)
		return -1;
	int p[2];
	if (pipe2(p, O_CLOEXEC) < 0)
		return -1;
	ext_data_control_offer_v1_receive(c->sel->o, mime, p[1]);
	close(p[1]);
	wl_display_flush(c->wl->dpy);
	size_t cap = 65536, n = 0;
	uint8_t *buf = malloc(cap);
	uint64_t deadline = nx_now_us() + (uint64_t)timeout_ms * 1000;
	for (;;) {
		int left = (int)((deadline - nx_now_us()) / 1000);
		struct pollfd pf = { p[0], POLLIN, 0 };
		if (left <= 0 || poll(&pf, 1, left) <= 0) {
			NX_ERR("clipboard: timeout reading %s", mime);
			break;
		}
		if (n + 65536 > cap) {
			cap *= 2;
			uint8_t *nb = realloc(buf, cap);
			if (!nb)
				break;
			buf = nb;
		}
		ssize_t r = read(p[0], buf + n, cap - n);
		if (r < 0 && errno == EINTR)
			continue;
		if (r <= 0) {
			close(p[0]);
			*data = buf;
			*len = n;
			return 0;
		}
		n += (size_t)r;
	}
	close(p[0]);
	free(buf);
	return -1;
}

static void src_send(void *d, struct ext_data_control_source_v1 *s, const char *mime, int32_t fd)
{
	struct nx_wlclip *c = d;
	c->cbs.send(c->user, mime, fd);
}
static void src_cancelled(void *d, struct ext_data_control_source_v1 *s)
{
	struct nx_wlclip *c = d;
	if (c->src == s)
		c->src = NULL;
	ext_data_control_source_v1_destroy(s);
}
static const struct ext_data_control_source_v1_listener src_listener = { src_send, src_cancelled };

void nx_wlclip_set(struct nx_wlclip *c, const char *const *mimes, int n)
{
	struct ext_data_control_source_v1 *s = ext_data_control_manager_v1_create_data_source(c->wl->dc_mgr);
	ext_data_control_source_v1_add_listener(s, &src_listener, c);
	for (int i = 0; i < n; i++)
		ext_data_control_source_v1_offer(s, mimes[i]);
	ext_data_control_source_v1_offer(s, NX_CLIP_MARKER);
	ext_data_control_device_v1_set_selection(c->dev, s);
	if (c->src)
		ext_data_control_source_v1_destroy(c->src);
	c->src = s;
	wl_display_flush(c->wl->dpy);
}
