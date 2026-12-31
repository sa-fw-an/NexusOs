/* nexus-rdp: shared desktop session (monitors, capture, encode, cursor, input) */
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <linux/dma-buf.h>
#include <freerdp/codec/color.h>
#include <freerdp/codec/planar.h>
#include <freerdp/codec/progressive.h>
#include <freerdp/codec/region.h>
#include "capture.h"
#include "encoder.h"
#include "input.h"
#include "outputs.h"
#include "peer.h"
#include "session.h"
#include "cursor_theme.h"
#include "outputs.h"
#include "wl.h"

#define MAX_INFLIGHT 3
#define LAYOUT_DEBOUNCE_US 200000
#define HOME_DELAY_US 20000000
#define HOME_AGAIN_US 3000000
#define STATS_US 60000000 /* two journal lines per minute and screen; NX_STATS=seconds for measurements */

static void mon_frame(void *user, const struct nx_frame *f);
static void encode_and_send(struct nx_mon *m, const struct nx_frame *f, bool force_idr);

/* ---------------- layout ---------------- */

static int clampi(int v, int lo, int hi) { return v < lo ? lo : v > hi ? hi : v; }

void nx_layout_normalize(struct nx_layout *l)
{
	if (l->n > NX_MAX_MONS)
		l->n = NX_MAX_MONS; /* callers put the primary first */
	if (l->n < 1) {
		l->n = 1;
		l->m[0] = (struct nx_layout_mon){ 0, 0, 1920, 1080, 100, true };
	}
	/* primary first: it becomes RDP-1 */
	if (l->n == 2 && l->m[1].primary && !l->m[0].primary) {
		struct nx_layout_mon t = l->m[0];
		l->m[0] = l->m[1];
		l->m[1] = t;
	}
	for (int i = 0; i < l->n; i++) { /* from the network: no overflow below */
		l->m[i].x = clampi(l->m[i].x, -32768, 32767);
		l->m[i].y = clampi(l->m[i].y, -32768, 32767);
	}
	int minx = l->m[0].x, miny = l->m[0].y;
	for (int i = 0; i < l->n; i++) {
		struct nx_layout_mon *m = &l->m[i];
		m->w = clampi(m->w & ~1, 320, 4096);
		m->h = clampi(m->h & ~1, 240, 4096); /* a 4K screen on its side is 3840 high */
		if (m->scale_pct < 100 || m->scale_pct > 500)
			m->scale_pct = 100;
		if (m->x < minx) minx = m->x;
		if (m->y < miny) miny = m->y;
	}
	l->w = l->h = 0;
	for (int i = 0; i < l->n; i++) {
		struct nx_layout_mon *m = &l->m[i];
		m->x -= minx;
		m->y -= miny;
		if (m->x + m->w > l->w) l->w = m->x + m->w;
		if (m->y + m->h > l->h) l->h = m->y + m->h;
	}
}

static int along(int a, int alen, double as, int b, int blen, double bs)
{
	if (b >= a + alen) /* b lies after a: at a's end, keeping any gap */
		return (int)(alen / as + 0.5) + (int)((b - a - alen) / as + 0.5);
	if (b + blen <= a) /* before a */
		return -(int)(blen / bs + 0.5) - (int)((a - b - blen) / bs + 0.5);
	return (int)((b - a) / as); /* side by side in the other direction */
}

void nx_layout_logical(const struct nx_layout *l, int x[NX_MAX_MONS], int y[NX_MAX_MONS])
{
	x[0] = y[0] = 0;
	int minx = 0, miny = 0;
	const struct nx_layout_mon *a = &l->m[0];
	for (int i = 1; i < l->n; i++) {
		const struct nx_layout_mon *b = &l->m[i];
		x[i] = along(a->x, a->w, a->scale_pct / 100.0, b->x, b->w, b->scale_pct / 100.0);
		y[i] = along(a->y, a->h, a->scale_pct / 100.0, b->y, b->h, b->scale_pct / 100.0);
		if (x[i] < minx) minx = x[i];
		if (y[i] < miny) miny = y[i];
	}
	for (int i = 0; i < l->n; i++) {
		x[i] -= minx;
		y[i] -= miny;
	}
}

static bool layout_equal(const struct nx_layout *a, const struct nx_layout *b)
{
	if (a->n != b->n)
		return false;
	for (int i = 0; i < a->n; i++)
		if (a->m[i].x != b->m[i].x || a->m[i].y != b->m[i].y || a->m[i].w != b->m[i].w ||
		    a->m[i].h != b->m[i].h || a->m[i].scale_pct != b->m[i].scale_pct)
			return false;
	return true;
}

/* ---------------- peers ---------------- */

static int ntiles(const struct nx_mon *m) { return ((m->l.w + 63) / 64) * ((m->l.h + 63) / 64); }

static bool peer_ready(struct nx_session *s, struct nx_peer *p)
{
	return p->gfx_ready && p->layout_serial == s->layout_serial && !p->suppressed &&
	       nx_peer_can_send(p);
}

static bool any_ready(struct nx_session *s)
{
	for (int i = 0; i < s->npeers; i++)
		if (peer_ready(s, s->peers[i]))
			return true;
	return false;
}

/* ---------------- cursor ---------------- */

static uint32_t fnv1a(const uint8_t *d, size_t n)
{
	uint32_t h = 2166136261u;
	for (size_t i = 0; i < n; i++)
		h = (h ^ d[i]) * 16777619u;
	return h;
}

static void broadcast_cursor(struct nx_session *s)
{
	for (int i = 0; i < s->npeers; i++)
		nx_peer_send_cursor(s->peers[i]);
}

static void set_cursor(struct nx_mon *m, const uint8_t *argb, int w, int h, int hx, int hy, const char *what)
{
	struct nx_session *s = m->s;
	struct nx_cursor_state *c = &s->cursor;
	size_t n = (size_t)w * h * 4;
	uint32_t hsh = fnv1a(argb, n) ^ (uint32_t)(hx * 31 + hy);
	c->on_mon = m->idx;
	bool was_visible = c->visible;
	c->visible = true;
	if (hsh == c->hash && c->argb) {
		if (!was_visible) {
			c->serial++;
			broadcast_cursor(s);
		}
		return;
	}
	uint8_t *copy = malloc(n);
	if (!copy)
		return;
	memcpy(copy, argb, n);
	free(c->argb);
	c->argb = copy;
	c->w = w;
	c->h = h;
	c->hot_x = hx;
	c->hot_y = hy;
	c->hash = hsh;
	c->serial++;
	if (getenv("NX_CURSOR_DEBUG"))
		NX_LOG("cursor %dx%d hot %d,%d: %s", w, h, hx, hy, what);
	broadcast_cursor(s);
}

/* the theme shape under the cursor, from one capture with the cursor painted in */
static void painted_frame(void *user, const struct nx_frame *f)
{
	struct nx_mon *m = user;
	struct nx_session *s = m->s;
	if (!f->data || !m->ncand || !m->cur || !s->ctheme)
		return;
	if (f->width != m->l.w || f->height != m->l.h) {
		m->ncand = 0;
		return;
	}
	/* where is the pointer on this output, in buffer pixels? */
	int gx, gy, mx = 0, my = 0;
	if (!nx_outputs_cursorpos(&gx, &gy) || sscanf(m->pos, "%dx%d", &mx, &my) != 2) {
		m->ncand = 0;
		return;
	}
	double sc = m->l.scale_pct / 100.0;
	int px = (int)((gx - mx) * sc + 0.5), py = (int)((gy - my) * sc + 0.5);
	double err = 1e9;
	int best = nx_ctheme_match(s->ctheme, m->cand, m->ncand > 0 ? m->ncand : 0, m->cand_w, m->cand_h, f->data,
	                           f->width, f->height, f->stride, px, py, &err);
	if (getenv("NX_CURSOR_DEBUG"))
		NX_LOG("cursor: %d candidates at %d,%d -> %s (err %.1f)", m->ncand, px, py,
		       best >= 0 ? nx_ctheme_shape(s->ctheme, best) : "none (hidden?)", err);
	if (best >= 0 && m->ncand < 0) /* identified from all shapes: use the theme hotspot */
		nx_ctheme_hotspot(s->ctheme, best, m->cand_w, m->cand_h, &m->cand_hx, &m->cand_hy);
	if (best < 0) {
		/* nothing of any candidate is on screen: the app hid the pointer */
		if (s->cursor.visible && s->cursor.on_mon == m->idx) {
			s->cursor.visible = false;
			s->cursor.serial++;
			broadcast_cursor(s);
		}
	} else
		set_cursor(m, nx_ctheme_image(s->ctheme, best, m->cand_w, m->cand_h), m->cand_w, m->cand_h, m->cand_hx,
		           m->cand_hy, nx_ctheme_shape(s->ctheme, best));
	m->ncand = 0;
}

static void cur_image(void *user, const struct nx_cursor_img *img)
{
	struct nx_mon *m = user;
	struct nx_session *s = m->s;
	size_t n = (size_t)img->w * img->h * 4;
	bool any = false;
	for (size_t i = 3; i < n; i += 4)
		if (img->argb[i]) {
			any = true;
			break;
		}
	if (any) { /* a client-surface cursor: Hyprland gives us the real pixels */
		set_cursor(m, img->argb, img->w, img->h, img->hot_x, img->hot_y, "client surface");
		return;
	}
	/* compositor-drawn theme cursor: only size + hotspot are known */
	if (!s->ctheme && !(s->ctheme = nx_ctheme_load()))
		return;
	int cand[48];
	int nc = nx_ctheme_candidates(s->ctheme, img->w, img->h, img->hot_x, img->hot_y, cand, 48);
	if (nc == 1) {
		set_cursor(m, nx_ctheme_image(s->ctheme, cand[0], img->w, img->h), img->w, img->h, img->hot_x, img->hot_y,
		           nx_ctheme_shape(s->ctheme, cand[0]));
		return;
	}
	if (nc == 0) /* unknown size/hotspot (e.g. not reported yet): try every shape */
		nc = -1;
	/* several shapes share this hotspot: look at one painted frame */
	if (nc > 0)
		memcpy(m->cand, cand, sizeof(int) * (size_t)nc);
	m->ncand = nc;
	m->cand_w = img->w;
	m->cand_h = img->h;
	m->cand_hx = img->hot_x;
	m->cand_hy = img->hot_y;
	if (!m->pcap && m->out && !m->out->gone)
		m->pcap = nx_capture_new(s->srv->wl, m->out, true, false, painted_frame, m);
	if (m->pcap)
		nx_capture_request(m->pcap);
}

static void cur_visible(void *user, bool inside)
{
	struct nx_mon *m = user;
	struct nx_cursor_state *c = &m->s->cursor;
	if (inside) {
		c->on_mon = m->idx;
		c->visible = true;
	} else if (c->on_mon == m->idx) {
		c->visible = false;
		c->on_mon = -1;
	} else
		return;
	c->serial++;
	broadcast_cursor(m->s);
}

static const struct nx_cursor_cbs cursor_cbs = { cur_image, cur_visible };

/* ---------------- monitors ---------------- */

static void mon_free(struct nx_mon *m, bool remove_output)
{
	nx_cursor_free(m->cur);
	nx_capture_free(m->pcap);
	m->pcap = NULL;
	m->ncand = 0;
	nx_capture_free(m->cap);
	nx_enc_free(m->enc);
	if (m->planar)
		progressive_context_free(m->planar);
	free(m->shadow);
	m->shadow = NULL;
	free(m->lossy);
	m->lossy = NULL;
	if (m->planar2)
		freerdp_bitmap_planar_context_free(m->planar2);
	m->planar2 = NULL;
	m->planar = NULL;
	m->nrefine = 0;
	m->refine_all = false;
	m->cur = NULL;
	m->cap = NULL;
	m->enc = NULL;
	m->cap_pending = m->have_frame = false;
	m->last = NULL;
	m->out = NULL;
	if (remove_output && m->created) {
		NX_LOG("removing output %s", m->name);
		nx_outputs_remove(m->name);
		m->created = false;
		nx_output_op_mark(m->s->srv);
	}
}

static bool mon_configure(struct nx_session *s, struct nx_mon *m, const struct nx_layout_mon *lm,
                          int lx, int ly, bool may_create)
{
	struct nx_wl *wl = s->srv->wl;
	double scale = lm->scale_pct / 100.0;
	char pos[48];
	snprintf(pos, sizeof(pos), "%dx%d", lx, ly);
	bool changed = !m->out || m->l.w != lm->w || m->l.h != lm->h || m->l.scale_pct != lm->scale_pct ||
	               m->l.x != lm->x || m->l.y != lm->y || strcmp(m->pos, pos);
	bool just_created = false;
	if (!m->out) {
		m->out = nx_wl_wait_output(wl, m->name, 0);
		if (m->out) {
			/* left over from a previous run (crash / restart): adopt it as ours, so the grace
			 * timer removes it later (hypr-rdp's HeadlessOutputGuard::adopt does the same) */
			NX_LOG("reusing existing output %s", m->name);
			m->created = true;
		} else {
			if (!may_create) {
				NX_ERR("not creating %s now: virtual monitors changed %llu s ago (cooldown %d s)", m->name,
				       (unsigned long long)((nx_now_us() - s->srv->last_output_op_us) / 1000000),
				       s->srv->cfg.output_cooldown_sec);
				return false;
			}
			NX_LOG("creating output %s (%dx%d@%d)", m->name, lm->w, lm->h, s->srv->cfg.fps);
			nx_output_op_mark(s->srv);
			if (nx_outputs_create(m->name, lm->w, lm->h, s->srv->cfg.fps, scale, pos) != 0) {
				NX_ERR("cannot create headless output %s", m->name);
				return false;
			}
			m->created = true;
			just_created = true;
		}
	}
	/* a new output already came up with the rule set before creation: one modeset, not two */
	if (changed && !just_created)
		nx_outputs_set_mode(m->name, lm->w, lm->h, s->srv->cfg.fps, scale, pos);
	snprintf(m->pos, sizeof(m->pos), "%s", pos);
	/* wait until the compositor reports the new mode; re-apply the rule once if it didn't take */
	uint64_t t_start = nx_now_us(), deadline = t_start + 3000000;
	bool reapplied = false;
	do {
		m->out = nx_wl_wait_output(wl, m->name, 100);
		if (!reapplied && m->out && (m->out->width != lm->w || m->out->height != lm->h) &&
		    nx_now_us() - t_start > 1000000) {
			reapplied = true;
			nx_outputs_set_mode(m->name, lm->w, lm->h, s->srv->cfg.fps, scale, pos);
		}
	} while ((!m->out || m->out->width != lm->w || m->out->height != lm->h) && nx_now_us() < deadline);
	if (!m->out) {
		NX_ERR("output %s did not appear", m->name);
		return false;
	}
	if (m->out->width != lm->w || m->out->height != lm->h)
		NX_ERR("output %s is %dx%d, wanted %dx%d", m->name, m->out->width, m->out->height, lm->w, lm->h);
	m->l = *lm;
	m->need_idr = true;
	if (!m->cap) {
		/* progressive needs the pixels on the CPU: shm (cached) beats reading a dmabuf */
		bool dma = s->srv->cfg.dmabuf && !m->shm_only && s->srv->cfg.codec == NX_CODEC_AVC;
		m->cap = nx_capture_new(wl, m->out, s->srv->cfg.paint_cursor, dma, mon_frame, m);
		m->cap_pending = false;
	}
	if (!m->cur && !s->srv->cfg.paint_cursor)
		m->cur = nx_cursor_new(wl, m->out, &cursor_cbs, m);
	NX_LOG("monitor %s: %dx%d at %d,%d (desktop) scale %.2f, hyprland pos %s", m->name, lm->w, lm->h,
	       lm->x, lm->y, scale, pos);
	return true;
}

static void apply_layout(struct nx_session *s, const struct nx_layout *l)
{
	int base_x = nx_outputs_base_x();
	struct nx_layout ok = *l;
	/* decided once per layout, so RDP-1 and RDP-2 of the same layout are created together */
	uint64_t now = nx_now_us();
	bool may_create = !s->srv->last_output_op_us ||
	                  now - s->srv->last_output_op_us >= (uint64_t)s->srv->cfg.output_cooldown_sec * 1000000;
	int lx[NX_MAX_MONS], ly[NX_MAX_MONS];
	nx_layout_logical(l, lx, ly);
	s->applying = true;
	s->wish_at = 0;
	for (int i = 0; i < l->n; i++) {
		if (!mon_configure(s, &s->mons[i], &l->m[i], base_x + lx[i], ly[i], may_create)) {
			ok.n = i; /* drop the failed monitors */
			break;
		}
	}
	s->applying = false;
	if (ok.n < l->n && ok.n > 0) { /* e.g. the second screen, within the cooldown: later, not never */
		s->wish = *l;
		uint64_t cool = (uint64_t)s->srv->cfg.output_cooldown_sec * 1000000;
		uint64_t at = s->srv->last_output_op_us + cool;
		s->wish_at = at > now + 1000000 ? at : now + 5000000;
		NX_LOG("%d of %d screens for now, the rest in %llu s", ok.n, l->n, (unsigned long long)((s->wish_at - now) / 1000000));
	}
	if (ok.n == 0)
		return;
	l = &ok;
	for (int i = l->n; i < s->nmons; i++) {
		/* else the compositor chooses where its windows go, and that may be the panel behind a closed lid */
		nx_outputs_move_workspaces(s->mons[i].name, s->mons[0].name);
		mon_free(&s->mons[i], true);
	}
	s->nmons = l->n;
	s->layout = *l;
	s->layout_serial++;

	struct nx_output *outs[NX_MAX_MONS];
	struct nx_rect rects[NX_MAX_MONS];
	for (int i = 0; i < s->nmons; i++) {
		outs[i] = s->mons[i].out;
		rects[i] = (struct nx_rect){ s->mons[i].l.x, s->mons[i].l.y, s->mons[i].l.w, s->mons[i].l.h };
	}
	nx_input_set_outputs(s->in, s->nmons, outs, rects);
	NX_LOG("layout #%u: %d monitor(s), desktop %dx%d", s->layout_serial, s->nmons, l->w, l->h);
	for (int i = 0; i < s->npeers; i++)
		if (s->peers[i]->gfx_ready)
			nx_gfx_reset(s->peers[i]);
	nx_session_kick(s);
}

static void set_layout(struct nx_session *s, const struct nx_layout *l)
{
	if (layout_equal(&s->layout, l))
		s->wish_at = 0; /* nobody waits for the missing screen any more */
	else
		apply_layout(s, l);
}

/* ---------------- frames ---------------- */

#define REFINE_IDLE_US 300000

static void refine_add(struct nx_mon *m, const struct nx_rect *r, int n)
{
	m->last_motion = nx_now_us();
	if (!m->s->srv->cfg.refine)
		return;
	if (n == 0) {
		m->refine_all = true;
		return;
	}
	for (int i = 0; i < n && !m->refine_all; i++) {
		struct nx_rect a = r[i];
		bool merged = false;
		for (int j = 0; j < m->nrefine; j++) {
			struct nx_rect *b = &m->refine[j];
			/* merge when overlapping or close (within 32 px) */
			if (a.x <= b->x + b->w + 32 && b->x <= a.x + a.w + 32 && a.y <= b->y + b->h + 32 &&
			    b->y <= a.y + a.h + 32) {
				int x0 = a.x < b->x ? a.x : b->x, y0 = a.y < b->y ? a.y : b->y;
				int x1 = a.x + a.w > b->x + b->w ? a.x + a.w : b->x + b->w;
				int y1 = a.y + a.h > b->y + b->h ? a.y + a.h : b->y + b->h;
				*b = (struct nx_rect){ x0, y0, x1 - x0, y1 - y0 };
				merged = true;
				break;
			}
		}
		if (!merged) {
			if (m->nrefine == 16)
				m->refine_all = true;
			else
				m->refine[m->nrefine++] = a;
		}
	}
}

/* re-send still areas with the progressive (RemoteFX, 4:4:4) codec over the H.264 4:2:0
 * approximation: sharp text once the screen stops moving */
static void refine_mon(struct nx_mon *m)
{
	struct nx_session *s = m->s;
	const struct nx_frame *f = m->last;
	if (!f || f->width != m->l.w || f->height != m->l.h)
		return;
	const uint8_t *px = f->data;
	void *map = NULL;
	size_t maplen = 0;
	if (!px) {
		maplen = f->dmabuf_size;
		map = mmap(NULL, maplen, PROT_READ, MAP_SHARED, f->dmabuf_fd, 0);
		if (map == MAP_FAILED)
			return;
		struct dma_buf_sync sy = { DMA_BUF_SYNC_START | DMA_BUF_SYNC_READ };
		ioctl(f->dmabuf_fd, DMA_BUF_IOCTL_SYNC, &sy);
		px = (const uint8_t *)map + f->offset;
	}
	int stride = f->data ? f->stride : (int)f->pitch;
	uint64_t t0 = nx_now_us();
	if (!m->planar)
		m->planar = progressive_context_new(TRUE);
	struct nx_rect all = { 0, 0, m->l.w, m->l.h };
	const struct nx_rect *rs = m->refine_all ? &all : m->refine;
	int nr = m->refine_all ? 1 : m->nrefine;
	/* Hyprland often reports whole-output damage: find the 64x64 tiles that really changed
	 * since the last refinement by comparing with a shadow copy */
	size_t row = (size_t)m->l.w * 4;
	if (!m->shadow || !m->lossy || m->shadow_w != m->l.w || m->shadow_h != m->l.h) {
		/* lossy[] must match the shadow: H.264 sessions never run progressive_send, which used
		 * to be the only allocator (NULL write), and a DISP resize left it at the old size */
		free(m->shadow);
		free(m->lossy);
		m->shadow = calloc((size_t)m->l.h, row);
		m->lossy = calloc((size_t)ntiles(m), 1);
		m->shadow_w = m->l.w;
		m->shadow_h = m->l.h;
		if (!m->shadow || !m->lossy) {
			if (map) {
				struct dma_buf_sync sy = { DMA_BUF_SYNC_END | DMA_BUF_SYNC_READ };
				ioctl(f->dmabuf_fd, DMA_BUF_IOCTL_SYNC, &sy);
				munmap(map, maplen);
			}
			return;
		}
	}
	REGION16 reg;
	region16_init(&reg);
	for (int i = 0; i < nr; i++) {
		int x0 = (rs[i].x < 0 ? 0 : rs[i].x) & ~63, y0 = (rs[i].y < 0 ? 0 : rs[i].y) & ~63;
		int x1 = rs[i].x + rs[i].w > m->l.w ? m->l.w : rs[i].x + rs[i].w;
		int y1 = rs[i].y + rs[i].h > m->l.h ? m->l.h : rs[i].y + rs[i].h;
		for (int ty = y0; ty < y1; ty += 64)
			for (int tx = x0; tx < x1; tx += 64) {
				int tw = m->l.w - tx < 64 ? m->l.w - tx : 64, th = m->l.h - ty < 64 ? m->l.h - ty : 64;
				bool diff = false;
				for (int y = ty; y < ty + th; y++) {
					const uint8_t *a = px + (size_t)y * stride + (size_t)tx * 4;
					uint8_t *b = m->shadow + (size_t)y * row + (size_t)tx * 4;
					if (diff || memcmp(a, b, (size_t)tw * 4)) {
						diff = true;
						memcpy(b, a, (size_t)tw * 4);
					}
				}
				if (diff) {
					RECTANGLE_16 rr = { (UINT16)tx, (UINT16)ty, (UINT16)(tx + tw), (UINT16)(ty + th) };
					(void)region16_union_rect(&reg, &reg, &rr);
					m->lossy[(ty / 64) * ((m->l.w + 63) / 64) + tx / 64] = 1;
				}
			}
	}
	const RECTANGLE_16 *ext = region16_extents(&reg);
	struct nx_rect box = { ext->left, ext->top, ext->right - ext->left, ext->bottom - ext->top };
	BYTE *data = NULL;
	UINT32 len = 0;
	int rc = box.w > 0 ? progressive_compress(m->planar, px, (UINT32)(stride * m->l.h), PIXEL_FORMAT_BGRX32,
	                                          (UINT32)m->l.w, (UINT32)m->l.h, (UINT32)stride, &reg,
	                                          &data, &len)
	                   : 0;
	region16_uninit(&reg);
	if (map) {
		struct dma_buf_sync sy = { DMA_BUF_SYNC_END | DMA_BUF_SYNC_READ };
		ioctl(f->dmabuf_fd, DMA_BUF_IOCTL_SYNC, &sy);
		munmap(map, maplen);
	}
	uint64_t bytes = rc > 0 ? len : 0;
	for (int j = 0; j < s->npeers && rc > 0; j++) {
		struct nx_peer *p = s->peers[j];
		if (!p->gfx_ready || p->layout_serial != s->layout_serial || p->suppressed || p->need_idr[m->idx] ||
		    nx_gfx_inflight(p) != 0) /* only into an empty pipe: never delays live frames */
			continue;
		nx_gfx_send_progressive(p, m->idx, data, len, &box);
	}
	m->nrefine = 0;
	m->refine_all = false;
	m->refines++;
	m->refine_bytes += bytes;
	m->refine_us += nx_now_us() - t0;
}

/* progressive mode: after stillness, re-send the touched area losslessly (planar = exact RGB) */
/* Lossless pass: re-send still, lossy tiles with Planar (exact RGB). Paced: only to peers
 * with an empty pipe and a fast link (it is ~5 MB for a full photo screen; progressive is
 * already within ~1.6/255, so slow links skip it), at most one link budget per tick. */
#define REFINE_MIN_MBPS 40.0
static void refine_planar(struct nx_mon *m)
{
	struct nx_session *s = m->s;
	if (!m->lossy || !m->shadow || m->shadow_w != m->l.w || m->shadow_h != m->l.h) {
		m->nrefine = 0;
		m->refine_all = false;
		return;
	}
	struct nx_peer *el[NX_MAX_PEERS];
	int ne = 0;
	uint64_t budget = UINT64_MAX;
	for (int j = 0; j < s->npeers; j++) {
		struct nx_peer *p = s->peers[j];
		if (!peer_ready(s, p) || p->need_idr[m->idx] || nx_gfx_inflight(p) != 0 ||
		    nx_link_mbps(&p->link) < REFINE_MIN_MBPS)
			continue;
		el[ne++] = p;
		uint64_t b = nx_link_budget(&p->link);
		if (b < budget)
			budget = b;
	}
	if (!ne)
		return; /* try again on a later tick */
	uint64_t t0 = nx_now_us();
	if (!m->planar2)
		m->planar2 = freerdp_bitmap_planar_context_new(PLANAR_FORMAT_HEADER_RLE, 64, 64);
	int cap = 0, nt = 0;
	struct nx_rect *tr = NULL;
	uint8_t **td = NULL;
	uint32_t *tl = NULL;
	uint64_t bytes = 0;
	int ntx = (m->l.w + 63) / 64, n = ntiles(m);
	bool done = true;
	for (int t = 0; t < n; t++) {
		if (!m->lossy[t])
			continue;
		if (bytes >= budget) {
			done = false;
			break;
		}
		m->lossy[t] = 0;
		int tx = (t % ntx) * 64, ty = (t / ntx) * 64;
		int tw = m->l.w - tx < 64 ? m->l.w - tx : 64, th = m->l.h - ty < 64 ? m->l.h - ty : 64;
		if (nt == cap) {
			cap = cap ? cap * 2 : 256;
			tr = realloc(tr, (size_t)cap * sizeof(*tr));
			td = realloc(td, (size_t)cap * sizeof(*td));
			tl = realloc(tl, (size_t)cap * sizeof(*tl));
		}
		freerdp_bitmap_planar_context_reset(m->planar2, (UINT32)tw, (UINT32)th);
		freerdp_planar_topdown_image(m->planar2, TRUE);
		UINT32 len = 0;
		BYTE *d = freerdp_bitmap_compress_planar(m->planar2, m->shadow + (size_t)ty * m->l.w * 4 + (size_t)tx * 4,
		                                         PIXEL_FORMAT_BGRX32, (UINT32)tw, (UINT32)th,
		                                         (UINT32)m->l.w * 4, NULL, &len);
		if (!d)
			continue;
		tr[nt] = (struct nx_rect){ tx, ty, tw, th };
		td[nt] = d;
		tl[nt] = len;
		bytes += len;
		nt++;
	}
	for (int j = 0; j < ne; j++)
		for (int o = 0; o < nt; o += 128)
			nx_gfx_send_planar(el[j], m->idx, nt - o < 128 ? nt - o : 128, tr + o, td + o, tl + o);
	for (int t = 0; t < nt; t++)
		free(td[t]);
	free(tr);
	free(td);
	free(tl);
	if (done) {
		m->nrefine = 0;
		m->refine_all = false;
	}
	m->refines++;
	m->refine_bytes += bytes;
	m->refine_us += nx_now_us() - t0;
}

/* RemoteFX progressive path. The shadow holds the newest picture; every peer has a bitmap of
 * 64x64 tiles that changed since its last frame. A peer that can't take a frame right now
 * (flow control) simply accumulates tiles: no full-screen refresh, and its next frame carries
 * exactly what it missed. Exact-ish colours (~1.6/255), sharp text, CPU encode. */

static uint8_t *peer_stale(struct nx_peer *p, struct nx_mon *m)
{
	int n = ntiles(m);
	if (!p->stale[m->idx] || p->stale_n[m->idx] != n) {
		free(p->stale[m->idx]);
		p->stale[m->idx] = malloc((size_t)n);
		memset(p->stale[m->idx], 1, (size_t)n); /* new/resized: everything */
		p->stale_n[m->idx] = n;
	}
	return p->stale[m->idx];
}

/* send each ready peer the tiles it is missing, encoded from the shadow */
static void progressive_flush(struct nx_mon *m, uint64_t t_ready)
{
	struct nx_session *s = m->s;
	if (!m->shadow || m->shadow_w != m->l.w || m->shadow_h != m->l.h)
		return;
	if (!m->planar)
		m->planar = progressive_context_new(TRUE);
	int ntx = (m->l.w + 63) / 64, n = ntiles(m);
	for (int i = 0; i < s->npeers; i++) {
		struct nx_peer *p = s->peers[i];
		if (!peer_ready(s, p))
			continue;
		uint8_t *st = peer_stale(p, m);
		if (p->need_idr[m->idx]) {
			memset(st, 1, (size_t)n);
			p->need_idr[m->idx] = false;
		}
		REGION16 reg;
		region16_init(&reg);
		int cnt = 0;
		for (int t = 0; t < n; t++) {
			if (!st[t])
				continue;
			int tx = (t % ntx) * 64, ty = (t / ntx) * 64;
			RECTANGLE_16 rr = { (UINT16)tx, (UINT16)ty, (UINT16)(tx + 64 > m->l.w ? m->l.w : tx + 64),
				            (UINT16)(ty + 64 > m->l.h ? m->l.h : ty + 64) };
			(void)region16_union_rect(&reg, &reg, &rr);
			cnt++;
		}
		if (!cnt) {
			region16_uninit(&reg);
			continue;
		}
		uint64_t t0 = nx_now_us();
		const RECTANGLE_16 *ext = region16_extents(&reg);
		struct nx_rect box = { ext->left, ext->top, ext->right - ext->left, ext->bottom - ext->top };
		BYTE *data = NULL;
		UINT32 len = 0;
		int rc = progressive_compress(m->planar, m->shadow, (UINT32)(m->l.w * 4 * m->l.h), PIXEL_FORMAT_BGRX32,
		                              (UINT32)m->l.w, (UINT32)m->l.h, (UINT32)m->l.w * 4, &reg, &data, &len);
		region16_uninit(&reg);
		uint64_t t1 = nx_now_us();
		if (rc <= 0)
			continue;
		nx_gfx_send_progressive(p, m->idx, data, len, &box);
		memset(st, 0, (size_t)n);
		m->st.frames++;
		m->st.bytes += len;
		m->st.enc_us += t1 - t0;
		if (t_ready)
			m->st.lat_us += nx_now_us() - t_ready;
		m->st.dmg_pct += (double)cnt * 100.0 / n;
	}
	m->need_idr = false;
}

static void progressive_send(struct nx_mon *m, const struct nx_frame *f, bool full)
{
	struct nx_session *s = m->s;
	if (!f->data)
		return; /* needs shm frames */
	size_t row = (size_t)m->l.w * 4;
	if (!m->shadow || !m->lossy || m->shadow_w != m->l.w || m->shadow_h != m->l.h) {
		free(m->shadow);
		m->shadow = calloc((size_t)m->l.h, row);
		m->shadow_w = m->l.w;
		m->shadow_h = m->l.h;
		free(m->lossy);
		m->lossy = calloc((size_t)ntiles(m), 1);
		full = true;
	}
	int ntx = (m->l.w + 63) / 64;
	struct nx_rect all = { 0, 0, m->l.w, m->l.h };
	const struct nx_rect *rs = (full || f->ndamage == 0) ? &all : f->damage;
	int nr = (full || f->ndamage == 0) ? 1 : f->ndamage;
	int changed = 0;
	for (int i = 0; i < nr; i++) {
		int x0 = (rs[i].x < 0 ? 0 : rs[i].x) & ~63, y0 = (rs[i].y < 0 ? 0 : rs[i].y) & ~63;
		int x1 = rs[i].x + rs[i].w > m->l.w ? m->l.w : rs[i].x + rs[i].w;
		int y1 = rs[i].y + rs[i].h > m->l.h ? m->l.h : rs[i].y + rs[i].h;
		for (int ty = y0; ty < y1; ty += 64)
			for (int tx = x0; tx < x1; tx += 64) {
				int tw = m->l.w - tx < 64 ? m->l.w - tx : 64, th = m->l.h - ty < 64 ? m->l.h - ty : 64;
				bool diff = full;
				for (int y = ty; y < ty + th; y++) {
					const uint8_t *a = f->data + (size_t)y * f->stride + (size_t)tx * 4;
					uint8_t *b = m->shadow + (size_t)y * row + (size_t)tx * 4;
					if (diff || memcmp(a, b, (size_t)tw * 4)) {
						diff = true;
						memcpy(b, a, (size_t)tw * 4);
					}
				}
				if (diff) {
					int t = (ty / 64) * ntx + tx / 64;
					m->lossy[t] = 1;
					for (int j = 0; j < s->npeers; j++)
						peer_stale(s->peers[j], m)[t] = 1;
					changed++;
				}
			}
	}
	if (changed)
		m->last_motion = nx_now_us();
	if (changed && s->srv->cfg.refine)
		m->nrefine = 1; /* lossless planar pass once it is still (see refine_planar) */
	progressive_flush(m, f->t_ready_us);
	if (f->t_present_us && f->t_present_us < f->t_ready_us)
		m->st.cap_us += f->t_ready_us - f->t_present_us;
}

static void encode_and_send(struct nx_mon *m, const struct nx_frame *f, bool force_idr)
{
	if (m->s->srv->cfg.codec == NX_CODEC_PROGRESSIVE) {
		progressive_send(m, f, force_idr || m->need_idr);
		return;
	}
	struct nx_session *s = m->s;
	bool ready[NX_MAX_PEERS], any = false, idr = force_idr || m->need_idr;
	for (int i = 0; i < s->npeers; i++) {
		ready[i] = peer_ready(s, s->peers[i]);
		any |= ready[i];
		if (ready[i] && s->peers[i]->need_idr[m->idx])
			idr = true;
	}
	if (!any) {
		m->missed = true; /* nx_session_kick sends the picture once a peer can take it */
		return; /* nobody can take it: drop before encoding (reference chain intact) */
	}
	uint8_t *bs;
	size_t len;
	uint64_t t0 = nx_now_us();
	bool dma = f->data == NULL;
	if (m->enc && (nx_enc_is_dmabuf(m->enc) != dma || nx_enc_width(m->enc) != f->width ||
	               nx_enc_height(m->enc) != f->height)) {
		nx_enc_free(m->enc);
		m->enc = NULL;
	}
	if (!m->enc) {
		m->enc = nx_enc_new(f->width, f->height, s->srv->cfg.fps, s->srv->cfg.qp, dma);
		if (!m->enc) {
			NX_ERR("%s: encoder init failed (dmabuf=%d)", m->name, dma);
			if (dma)
				m->shm_only = true; /* nx_enc_new: without zero-copy there is still libx264 */
			else
				s->no_avc = true; /* no H.264 at all: progressive on every link */
			s->reconfigure = true; /* not here: f belongs to the capture that would be freed */
			return;
		}
		idr = true;
	}
	int rc = dma ? nx_enc_encode_dmabuf(m->enc, f->dmabuf_fd, f->dmabuf_size, f->drm_format,
	                                    f->modifier, f->offset, f->pitch, idr, &bs, &len)
	             : nx_enc_encode(m->enc, f->data, f->stride, idr, &bs, &len);
	if (rc < 0 || len == 0) {
		NX_ERR("%s: encode failed", m->name);
		if (dma && ++m->enc_errors >= 3) { /* a lost GPU context stays lost: start over without zero-copy */
			m->shm_only = true;
			s->reconfigure = true;
		}
		m->missed = true;
		return;
	}
	m->enc_errors = 0;
	bool full = idr || m->missed; /* this frame's damage does not cover what a dropped one changed */
	m->missed = false;
	uint64_t t1 = nx_now_us();
	for (int i = 0; i < s->npeers; i++) {
		struct nx_peer *p = s->peers[i];
		if (!ready[i]) {
			p->need_idr[m->idx] = true;
			continue;
		}
		nx_peer_send_frame(p, m->idx, bs, len, idr, full ? NULL : f->damage, full ? 0 : f->ndamage);
		if (idr)
			p->need_idr[m->idx] = false;
	}
	m->need_idr = false;
	refine_add(m, full ? NULL : f->damage, full ? 0 : f->ndamage);
	{
		long area = 0;
		for (int i = 0; i < f->ndamage; i++)
			area += (long)f->damage[i].w * f->damage[i].h;
		m->st.dmg_rects += (unsigned)f->ndamage;
		m->st.dmg_pct += f->ndamage ? (double)area * 100.0 / ((double)m->l.w * m->l.h) : 100.0;
	}
	uint64_t t2 = nx_now_us();
	m->st.frames++;
	m->st.idr += idr;
	m->st.bytes += len;
	m->st.enc_us += t1 - t0;
	m->st.lat_us += t2 - f->t_ready_us;
	if (f->t_present_us && f->t_present_us < f->t_ready_us)
		m->st.cap_us += f->t_ready_us - f->t_present_us;
}

static void mon_frame(void *user, const struct nx_frame *f)
{
	struct nx_mon *m = user;
	m->cap_pending = false;
	m->last = f;
	m->have_frame = true;
	if (m->s->applying)
		return; /* in between two layouts: the new one starts with a full picture */
	if (f->width != m->l.w || f->height != m->l.h) {
		m->need_idr = true; /* output is being resized: wait for the right size */
		/* something else changed our output (monitor rules re-applied, another tool):
		 * put the client's mode back instead of showing a black screen */
		uint64_t now = nx_now_us();
		if (now - m->last_fix_us > 1500000) {
			m->last_fix_us = now;
			NX_LOG("%s is %dx%d but the client wants %dx%d: re-applying mode", m->name, f->width,
			       f->height, m->l.w, m->l.h);
			nx_outputs_set_mode(m->name, m->l.w, m->l.h, m->s->srv->cfg.fps, m->l.scale_pct / 100.0,
			                    m->pos[0] ? m->pos : NULL);
		}
		nx_session_kick(m->s);
		return;
	}
	encode_and_send(m, f, false);
	nx_session_kick(m->s);
}

void nx_session_kick(struct nx_session *s)
{
	if (!any_ready(s))
		return;
	for (int i = 0; i < s->nmons; i++) {
		struct nx_mon *m = &s->mons[i];
		/* a peer that needs a key frame on a static screen: re-encode the last frame */
		if (s->srv->cfg.codec == NX_CODEC_PROGRESSIVE) {
			progressive_flush(m, 0); /* peers that were throttled get what they missed */
			if (m->cap && !m->cap_pending && any_ready(s)) {
				m->cap_pending = true;
				nx_capture_request(m->cap);
			}
			continue;
		}
		bool want_idr = false;
		for (int j = 0; j < s->npeers; j++)
			if (peer_ready(s, s->peers[j]) && s->peers[j]->need_idr[i])
				want_idr = true;
		if ((want_idr || m->missed) && m->have_frame && m->last && m->last->width == m->l.w &&
		    m->last->height == m->l.h)
			encode_and_send(m, m->last, want_idr);
		if (m->cap && !m->cap_pending && any_ready(s)) {
			m->cap_pending = true;
			nx_capture_request(m->cap);
		}
	}
}

void nx_session_refresh(struct nx_session *s)
{
	for (int i = 0; i < s->nmons; i++)
		s->mons[i].need_idr = true;
	for (int j = 0; j < s->npeers; j++)
		for (int i = 0; i < NX_MAX_MONS; i++)
			s->peers[j]->need_idr[i] = true;
	nx_session_kick(s);
}

/* ---------------- lifecycle ---------------- */

struct nx_session *nx_session_attach(struct nx_server *srv, struct nx_peer *p,
                                     const struct nx_layout *l, uint32_t kbd_lcid)
{
	struct nx_session *s = srv->session;
	const char *layout, *variant;
	nx_input_layout_from_lcid(kbd_lcid, &layout, &variant);
	bool fresh = !s;
	if (!s) {
		s = calloc(1, sizeof(*s));
		s->srv = srv;
		s->cursor.on_mon = -1;
		for (int i = 0; i < NX_MAX_MONS; i++) {
			s->mons[i].s = s;
			s->mons[i].idx = i;
			/* NX_OUTPUT_PREFIX: tests use their own names so they never touch a live RDP-N */
			const char *pre = getenv("NX_OUTPUT_PREFIX");
			snprintf(s->mons[i].name, sizeof(s->mons[i].name), "%s%d", pre && *pre ? pre : "RDP-", i + 1);
		}
		s->in = nx_input_new(srv->wl, layout, variant);
		srv->session = s;
		/* Cloudflare tunnel clients arrive from loopback and always measure as "far": start them
		 * on VAAPI H.264 (dmabuf, zero-copy) instead of 3+ s of CPU progressive + shm copies
		 * before codec=auto switches anyway */
		const char *host = p->ctx.peer ? p->ctx.peer->hostname : NULL;
		if (srv->cfg.codec_auto && host &&
		    (!strncmp(host, "127.", 4) || !strcmp(host, "::1") || !strncmp(host, "::ffff:127.", 11))) {
			srv->cfg.codec = NX_CODEC_AVC;
			srv->cfg.codec_switch_us = nx_now_us();
			NX_LOG("tunnel client: starting with H.264 (VAAPI)");
		}
	} else {
		nx_input_set_layout(s->in, layout, variant);
		if (s->remove_at)
			NX_LOG("reconnect within grace period: reusing outputs");
	}
	if (s->npeers >= NX_MAX_PEERS)
		return NULL;
	bool again = s->remove_at != 0;
	s->remove_at = s->home_at = 0;
	s->peers[s->npeers++] = p;
	s->owner = p; /* latest client's layout wins */
	set_layout(s, l);
	if (s->nmons == 0) {
		nx_session_detach(s, p);
		return NULL;
	}
	if (fresh) {
		bool lid = srv->cfg.lid_mode && !nx_outputs_internal_active();
		if (lid) {
			NX_LOG("internal panel is off: moving its workspaces to %s", s->mons[0].name);
			nx_outputs_move_workspaces("eDP-1", s->mons[0].name);
			s->lid_takeover = true;
		}
		if (srv->cfg.focus_output || lid)
			nx_outputs_focus(s->mons[0].name);
	}
	if (!fresh && again) {
		if (s->homed)
			nx_outputs_windows_back(s->mons[0].name);
		s->homed = false;
		if (srv->cfg.focus_output)
			nx_outputs_focus(s->mons[0].name);
	}
	for (int i = 0; i < s->nmons; i++)
		s->mons[i].st.t0 = nx_now_us();
	return s;
}

void nx_session_detach(struct nx_session *s, struct nx_peer *p)
{
	int j = 0;
	for (int i = 0; i < s->npeers; i++)
		if (s->peers[i] != p)
			s->peers[j++] = s->peers[i];
	s->npeers = j;
	if (s->pending_peer == p) {
		s->pending_peer = NULL;
		s->pending_at = 0;
	}
	if (s->owner == p)
		s->owner = s->npeers ? s->peers[s->npeers - 1] : NULL;
	/* whoever leaves may be holding keys (the session's keyboard is shared): release them now,
	 * not only when the last client goes (gnome-remote-desktop releases on every teardown) */
	nx_input_release_all(s->in, "client disconnected");
	if (s->npeers == 0) {
		s->remove_at = nx_now_us() + (uint64_t)s->srv->cfg.grace_sec * 1000000;
		NX_LOG("last client gone: keeping outputs for %d s", s->srv->cfg.grace_sec);
		/* somebody may sit at the computer: keyboard and pointer return to its own screen at once, the windows
		 * after a while, so that a short network failure does not move them to and fro */
		s->home_late = !nx_outputs_focus_home();
		s->home_at = nx_now_us() + HOME_DELAY_US;
	}
}

void nx_session_request_layout(struct nx_session *s, struct nx_peer *p, const struct nx_layout *l)
{
	s->pending = *l;
	s->pending_peer = p;
	s->pending_at = nx_now_us() + LAYOUT_DEBOUNCE_US;
}

void nx_session_peer_ready(struct nx_session *s, struct nx_peer *p)
{
	if (!nx_gfx_reset(p))
		NX_ERR("gfx reset failed");
	nx_peer_send_cursor(p);
	nx_session_kick(s);
}

static void op_path(char *buf, size_t n)
{
	const char *rt = getenv("XDG_RUNTIME_DIR");
	snprintf(buf, n, "%s/nexus-rdp-output-op", rt && *rt ? rt : "/tmp");
}

void nx_output_op_mark(struct nx_server *srv)
{
	srv->last_output_op_us = nx_now_us(); /* CLOCK_MONOTONIC: valid across restarts in this boot */
	char path[512];
	op_path(path, sizeof(path));
	FILE *f = fopen(path, "w");
	if (f) {
		fprintf(f, "%llu\n", (unsigned long long)srv->last_output_op_us);
		fclose(f);
	}
}

uint64_t nx_output_op_load(void)
{
	char path[512];
	unsigned long long v = 0;
	op_path(path, sizeof(path));
	FILE *f = fopen(path, "r");
	if (f) {
		if (fscanf(f, "%llu", &v) != 1)
			v = 0;
		fclose(f);
	}
	return v <= nx_now_us() ? v : 0;
}

void nx_session_destroy(struct nx_server *srv, bool remove_outputs)
{
	struct nx_session *s = srv->session;
	if (!s)
		return;
	for (int i = 0; i < NX_MAX_MONS; i++) /* also one that was ordered and came too late */
		mon_free(&s->mons[i], remove_outputs);
	nx_input_free(s->in);
	free(s->cursor.argb);
	nx_ctheme_free(s->ctheme);
	free(s);
	srv->session = NULL;
}

/* Someone removed one of our outputs (hyprctl, a Hyprland reload): end the session cleanly
 * instead of capturing a dead output, like gnome-remote-desktop terminates the session when
 * a monitor stream closes with an error. Clients reconnect through the admission gate. */
static bool end_if_vanished(struct nx_server *srv)
{
	struct nx_session *s = srv->session;
	for (int i = 0; i < s->nmons; i++) {
		if (s->mons[i].out && !s->mons[i].out->gone)
			continue;
		NX_ERR("output %s vanished: ending the session", s->mons[i].name);
		for (int k = 0; k < s->nmons; k++)
			if (s->mons[k].out && s->mons[k].out->gone)
				s->mons[k].created = false; /* nothing left to remove */
		while (s->npeers) /* not the ones that are still signing in */
			nx_peer_close(s->peers[0]->ctx.peer);
		nx_output_op_mark(srv);
		nx_session_destroy(srv, true); /* removes any sibling output that is still there */
		return true;
	}
	return false;
}

void nx_session_tick(struct nx_server *srv)
{
	struct nx_session *s = srv->session;
	if (!s)
		return;
	uint64_t now = nx_now_us();
	if (end_if_vanished(srv)) /* first: what follows uses the outputs */
		return;
	if (s->pending_at && now >= s->pending_at) {
		s->pending_at = 0;
		if (s->pending_peer)
			s->owner = s->pending_peer;
		set_layout(s, &s->pending);
	}
	if (s->wish_at && now >= s->wish_at && s->npeers) {
		struct nx_layout l = s->wish;
		s->wish_at = 0;
		NX_LOG("adding the screens that had to wait");
		apply_layout(s, &l);
	}
	if (end_if_vanished(srv)) /* it can go while a layout is being applied, too */
		return;
	if (s->home_at && now >= s->home_at) {
		/* its screen may be off (lid closed): the windows go there once somebody switches it on */
		s->homed = nx_outputs_windows_home();
		if (s->homed && s->home_late)
			nx_outputs_focus_home();
		s->home_late |= !s->homed;
		s->home_at = s->homed ? 0 : now + HOME_AGAIN_US;
	}
	if (s->reconfigure) {
		s->reconfigure = false;
		if (s->no_avc)
			srv->cfg.codec = NX_CODEC_PROGRESSIVE;
		nx_session_reconfigure(srv);
	}
	if (s->remove_at && now >= s->remove_at) {
		if (s->home_at) /* a grace shorter than that delay: they go home now, not lost with the screens */
			(void)nx_outputs_windows_home();
		NX_LOG("grace period over: removing virtual monitors");
		nx_session_destroy(srv, true);
		return;
	}
	/* The capture session was stopped by the compositor but the output is still there:
	 * recreate it after a pause (gnome-remote-desktop recreates a closed monitor stream after
	 * a timeout too), at most once per second */
	for (int i = 0; i < s->nmons; i++) {
		struct nx_mon *m = &s->mons[i];
		if (!m->out || !nx_capture_stopped(m->cap) || now - m->cap_restart_us < 1000000)
			continue;
		m->cap_restart_us = now;
		NX_LOG("%s: capture stopped, restarting it", m->name);
		nx_capture_free(m->cap);
		m->last = NULL; /* pointed into the old capture */
		m->have_frame = m->cap_pending = false;
		bool dma = srv->cfg.dmabuf && !m->shm_only && srv->cfg.codec == NX_CODEC_AVC;
		m->cap = nx_capture_new(srv->wl, m->out, srv->cfg.paint_cursor, dma, mon_frame, m);
		m->need_idr = true;
		nx_session_kick(s);
	}
	for (int j = 0; j < s->npeers; j++)
		nx_peer_net_tick(s->peers[j]);
	nx_session_kick(s); /* a client whose socket was full has no acknowledgement left to wake it */
	s->no_avc_peer = false;
	for (int j = 0; j < s->npeers; j++)
		if (s->peers[j]->gfx_ready && !s->peers[j]->h264)
			s->no_avc_peer = true;
	if (s->no_avc_peer && srv->cfg.codec == NX_CODEC_AVC) { /* a client without H.264: all share one encoder */
		srv->cfg.codec = NX_CODEC_PROGRESSIVE;
		nx_session_reconfigure(srv);
		return;
	}
	if (srv->cfg.codec_auto && s->npeers && !s->no_avc && !s->no_avc_peer) {
		/* worst link decides. Far (tunnel / internet) or slow -> H.264 (5-10x smaller);
		 * near and fast -> progressive + lossless (exact colours). Hysteresis: the wish must
		 * hold 3 s and switches are >= 15 s apart (a switch re-creates captures/encoders). */
		int want = NX_CODEC_PROGRESSIVE;
		bool known = true;
		for (int j = 0; j < s->npeers; j++) {
			const struct nx_link *l = &s->peers[j]->link;
			if (!l->have_ping_rtt && !l->bw) {
				known = false;
				continue;
			}
			bool far = l->base_rtt > (srv->cfg.codec == NX_CODEC_AVC ? 10000u : 15000u);
			double lim = srv->cfg.codec == NX_CODEC_AVC ? 40e6 : 25e6;
			bool slow = l->bw > 0 && l->bw < lim;
			if (far || slow)
				want = NX_CODEC_AVC;
		}
		if (known) {
			if (want != srv->cfg.codec_want) {
				srv->cfg.codec_want = want;
				srv->cfg.codec_want_since = now;
			}
			if (want != srv->cfg.codec && now - srv->cfg.codec_want_since > 3000000 &&
			    now - srv->cfg.codec_switch_us > 15000000) {
				srv->cfg.codec = want;
				srv->cfg.codec_switch_us = now;
				NX_LOG("codec auto: switching to %s", want == NX_CODEC_AVC ? "H.264 (slow or far link)"
				                                                          : "progressive (fast LAN)");
				nx_session_reconfigure(srv);
				return;
			}
		}
	}
	for (int i = 0; i < s->nmons; i++) {
		struct nx_mon *m = &s->mons[i];
		if ((m->nrefine || m->refine_all) && now - m->last_motion > REFINE_IDLE_US && any_ready(s)) {
			if (s->srv->cfg.codec == NX_CODEC_AVC)
				refine_mon(m);
			else
				refine_planar(m);
		}
	}
	static uint64_t stats_us;
	if (!stats_us)
		stats_us = getenv("NX_STATS") ? (uint64_t)atoi(getenv("NX_STATS")) * 1000000 + 1 : STATS_US;
	for (int i = 0; i < s->nmons; i++) {
		struct nx_mon *m = &s->mons[i];
		if (!m->st.t0 || now - m->st.t0 < stats_us)
			continue;
		if (m->refines) {
			NX_LOG("%s: %u lossless/sharp refinement(s), %.1f KB, %.1f ms each", m->name, m->refines,
			       m->refine_bytes / 1024.0, m->refine_us / 1000.0 / m->refines);
			m->refines = 0;
			m->refine_bytes = m->refine_us = 0;
		}
		double secs = (double)(now - m->st.t0) / 1e6;
		unsigned n = m->st.frames;
		uint64_t ack_us = 0;
		unsigned acks = 0;
		for (int j = 0; j < s->npeers; j++) {
			ack_us += s->peers[j]->ack_us;
			acks += s->peers[j]->acks;
			if (i == s->nmons - 1)
				s->peers[j]->ack_us = s->peers[j]->acks = 0;
		}
		if (n)
			NX_LOG("%s: %.1f fps, enc %.2f ms, ready->sent %.2f ms, present->ready %.2f ms, "
			       "%.1f KB/frame, %.2f Mbit/s, idr %u, peers %d, sent->ack %.2f ms, damage %.1f rects %.1f%%",
			       m->name, n / secs, m->st.enc_us / 1000.0 / n, m->st.lat_us / 1000.0 / n,
			       m->st.cap_us / 1000.0 / n, m->st.bytes / 1024.0 / n,
			       m->st.bytes * 8 / secs / 1e6, m->st.idr, s->npeers,
			       acks ? ack_us / 1000.0 / acks : 0.0, (double)m->st.dmg_rects / n, m->st.dmg_pct / n);
		if (i == 0)
			for (int j = 0; j < s->npeers; j++) {
				struct nx_link *l = &s->peers[j]->link;
				NX_LOG("link %s: rtt %.1f ms (base %.1f, %s), bandwidth %.1f Mbit/s, in flight %u frames / %.0f KB, budget %.0f KB",
				       s->peers[j]->ctx.peer ? s->peers[j]->ctx.peer->hostname : "?", nx_link_rtt_ms(l),
				       nx_link_base_rtt_ms(l), l->have_ping_rtt ? "auto-detect" : "frame acks",
				       nx_link_mbps(l), nx_gfx_inflight(s->peers[j]), l->inflight_bytes / 1024.0,
				       nx_link_budget(l) / 1024.0);
			}
		memset(&m->st, 0, sizeof(m->st));
		m->st.t0 = now;
	}
}

bool nx_layout_parse(const char *spec, struct nx_layout *l)
{
	memset(l, 0, sizeof(*l));
	const char *p = spec;
	int x = 0;
	while (p && *p && l->n < NX_MAX_MONS) {
		int w, h, sc = 100, used = 0;
		if (sscanf(p, "%dx%d%n", &w, &h, &used) < 2)
			return false;
		p += used;
		if (*p == '@') {
			sscanf(p + 1, "%d%n", &sc, &used);
			p += 1 + used;
		}
		l->m[l->n++] = (struct nx_layout_mon){ x, 0, w, h, (unsigned)sc, l->n == 0 };
		x += w;
		if (*p == '+')
			p++;
		else
			break;
	}
	nx_layout_normalize(l);
	return l->n > 0;
}

/* runtime switch (SIGHUP): codec / cursor mode / AVC range need new captures + encoders */
void nx_session_reconfigure(struct nx_server *srv)
{
	struct nx_session *s = srv->session;
	if (!s)
		return;
	for (int i = 0; i < s->nmons; i++) {
		struct nx_mon *m = &s->mons[i];
		nx_cursor_free(m->cur);
	nx_capture_free(m->pcap);
	m->pcap = NULL;
	m->ncand = 0;
		nx_capture_free(m->cap);
		nx_enc_free(m->enc);
		m->cur = NULL;
		m->cap = NULL;
		m->enc = NULL;
		m->cap_pending = m->have_frame = false;
		m->last = NULL;
		free(m->shadow);
		m->shadow = NULL;
		free(m->lossy);
		m->lossy = NULL;
		m->nrefine = 0;
		m->refine_all = false;
		bool dma = srv->cfg.dmabuf && !m->shm_only && srv->cfg.codec == NX_CODEC_AVC;
		m->cap = nx_capture_new(srv->wl, m->out, srv->cfg.paint_cursor, dma, mon_frame, m);
		if (!srv->cfg.paint_cursor)
			m->cur = nx_cursor_new(srv->wl, m->out, &cursor_cbs, m);
	}
	s->cursor.serial++;
	for (int j = 0; j < s->npeers; j++) {
		s->peers[j]->cursor_hidden = false;
		nx_peer_send_cursor(s->peers[j]);
	}
	nx_session_refresh(s);
}
