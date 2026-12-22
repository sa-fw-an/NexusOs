/* nexus-rdp: RDPEI touch + pen. Touch goes to a real uinput multitouch screen per monitor
 * (gestures, pinch, 10 fingers); without /dev/uinput access it falls back to pointer
 * emulation (1 finger = left button, 2 fingers = scroll). The pen behaves like a mouse. */
#include <stdlib.h>
#include <freerdp/channels/rdpei.h>
#include <freerdp/server/rdpei.h>
#include "input.h"
#include "peer.h"
#include "touch.h"
#include "mt_uinput.h"

static struct nx_input *IN(struct nx_touch *t);
struct nx_touch {
	struct nx_peer *p;
	RdpeiServerContext *ctx;
	struct nx_mt *mt[NX_MAX_MONS];
	uint32_t layout_serial;
	bool uinput_failed;
	int contact_mon[256]; /* monitor a contact went down on */
};

/* uinput touchscreens per monitor (recreated when the layout changes) */
static bool ensure_mt(struct nx_touch *t)
{
	struct nx_session *s = t->p->sess;
	if (!s || t->uinput_failed)
		return false;
	if (t->layout_serial == s->layout_serial && t->mt[0])
		return true;
	for (int i = 0; i < NX_MAX_MONS; i++) {
		nx_mt_free(t->mt[i]);
		t->mt[i] = NULL;
	}
	for (int i = 0; i < s->nmons; i++) {
		t->mt[i] = nx_mt_new(i, s->mons[i].name, s->mons[i].l.w, s->mons[i].l.h);
		if (!t->mt[i]) {
			t->uinput_failed = true;
			return false;
		}
	}
	t->layout_serial = s->layout_serial;
	return true;
}

static void contact(struct nx_touch *t, int id, int x, int y, int st)
{
	struct nx_session *s = t->p->sess;
	if (ensure_mt(t)) {
		int mi = 0;
		id &= 0xff;
		if (st == 0) {
			for (int i = 0; i < s->nmons; i++) {
				const struct nx_layout_mon *l = &s->mons[i].l;
				if (x >= l->x && y >= l->y && x < l->x + l->w && y < l->y + l->h)
					mi = i;
			}
			t->contact_mon[id] = mi;
		} else
			mi = t->contact_mon[id] < s->nmons ? t->contact_mon[id] : 0;
		nx_mt_contact(t->mt[mi], id, x - s->mons[mi].l.x, y - s->mons[mi].l.y, st);
		return;
	}
	if (IN(t))
		nx_input_touch(IN(t), id, x, y, st);
}



static struct nx_input *IN(struct nx_touch *t) { return t->p->sess ? t->p->sess->in : NULL; }

static int state_of(UINT32 f)
{
	if (f & RDPINPUT_CONTACT_FLAG_DOWN)
		return 0;
	if (f & (RDPINPUT_CONTACT_FLAG_UP | RDPINPUT_CONTACT_FLAG_CANCELED))
		return 2;
	return 1;
}

static UINT on_ready(RdpeiServerContext *ctx)
{
	struct nx_touch *t = ctx->user_data;
	NX_LOG("touch: %s supports %u touch points", t->p->ctx.peer->hostname, ctx->maxTouchPoints);
	return CHANNEL_RC_OK;
}

static UINT on_touch(RdpeiServerContext *ctx, const RDPINPUT_TOUCH_EVENT *ev)
{
	struct nx_touch *t = ctx->user_data;
	for (UINT16 f = 0; f < ev->frameCount; f++)
		for (UINT16 c = 0; c < ev->frames[f].contactCount; c++) {
			const RDPINPUT_CONTACT_DATA *d = &ev->frames[f].contacts[c];
			contact(t, (int)d->contactId, d->x, d->y, state_of(d->contactFlags));
		}
	return CHANNEL_RC_OK;
}

static UINT on_pen(RdpeiServerContext *ctx, const RDPINPUT_PEN_EVENT *ev)
{
	struct nx_touch *t = ctx->user_data;
	if (!IN(t))
		return CHANNEL_RC_OK;
	for (UINT16 f = 0; f < ev->frameCount; f++)
		for (UINT16 c = 0; c < ev->frames[f].contactCount; c++) {
			const RDPINPUT_PEN_CONTACT *d = &ev->frames[f].contacts[c];
			int st = state_of(d->contactFlags);
			/* hovering pen (in range, not in contact) just moves */
			if (st == 1 && !(d->contactFlags & RDPINPUT_CONTACT_FLAG_INCONTACT))
				nx_input_mouse(IN(t), PTR_FLAGS_MOVE, (UINT16)d->x, (UINT16)d->y);
			else
				nx_input_touch(IN(t), 100 + d->deviceId, d->x, d->y, st);
		}
	return CHANNEL_RC_OK;
}

static UINT on_released(RdpeiServerContext *ctx, BYTE id)
{
	struct nx_touch *t = ctx->user_data;
	contact(t, id, 0, 0, 2);
	return CHANNEL_RC_OK;
}

struct nx_touch *nx_touch_open(struct nx_peer *p)
{
	struct nx_touch *t = calloc(1, sizeof(*t));
	t->p = p;
	t->ctx = rdpei_server_context_new(p->vcm);
	if (!t->ctx) {
		free(t);
		return NULL;
	}
	t->ctx->user_data = t;
	t->ctx->onClientReady = on_ready;
	t->ctx->onTouchEvent = on_touch;
	t->ctx->onPenEvent = on_pen;
	t->ctx->onTouchReleased = on_released;
	if (rdpei_server_init(t->ctx) != CHANNEL_RC_OK ||
	    rdpei_server_send_sc_ready(t->ctx, RDPINPUT_PROTOCOL_V300, 0) != CHANNEL_RC_OK) {
		rdpei_server_context_free(t->ctx);
		free(t);
		return NULL;
	}
	NX_LOG("touch channel offered to %s", p->ctx.peer->hostname);
	return t;
}

HANDLE nx_touch_handle(struct nx_touch *t) { return rdpei_server_get_event_handle(t->ctx); }

BOOL nx_touch_check(struct nx_touch *t)
{
	HANDLE h = nx_touch_handle(t);
	if (h && WaitForSingleObject(h, 0) == WAIT_OBJECT_0)
		return rdpei_server_handle_messages(t->ctx) == CHANNEL_RC_OK;
	return TRUE;
}

void nx_touch_close(struct nx_touch *t)
{
	if (!t)
		return;
	for (int i = 0; i < NX_MAX_MONS; i++)
		nx_mt_free(t->mt[i]);
	rdpei_server_context_free(t->ctx);
	free(t);
}
