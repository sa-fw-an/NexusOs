/* nexus-rdp: RDPGFX (MS-RDPEGFX): caps negotiation, one surface per monitor, AVC420 frames */
#include <string.h>
#include <freerdp/codec/color.h>
#include <winpr/sysinfo.h>
#include "gate.h"
#include "peer.h"

static UINT on_caps_advertise(RdpgfxServerContext *ctx, const RDPGFX_CAPS_ADVERTISE_PDU *adv)
{
	struct nx_peer *p = ctx->custom;
	static const uint32_t prefer[] = {
		RDPGFX_CAPVERSION_107, RDPGFX_CAPVERSION_106, RDPGFX_CAPVERSION_105,
		RDPGFX_CAPVERSION_104, RDPGFX_CAPVERSION_103, RDPGFX_CAPVERSION_102,
		RDPGFX_CAPVERSION_101, RDPGFX_CAPVERSION_10,  RDPGFX_CAPVERSION_81,
	};
	for (size_t v = 0; v < sizeof(prefer) / sizeof(prefer[0]); v++) {
		for (UINT16 i = 0; i < adv->capsSetCount; i++) {
			const RDPGFX_CAPSET *cs = &adv->capsSets[i];
			if (cs->version != prefer[v])
				continue;
			RDPGFX_CAPSET caps = *cs;
			if (cs->version == RDPGFX_CAPVERSION_81)
				p->h264 = (cs->flags & RDPGFX_CAPS_FLAG_AVC420_ENABLED) != 0;
			else
				p->h264 = (cs->flags & RDPGFX_CAPS_FLAG_AVC_DISABLED) == 0;
			/* flags back as they came: FreeRDP's client ends the connection when its small cache is not confirmed */
			RDPGFX_CAPS_CONFIRM_PDU pdu = { .capsSet = &caps };
			p->caps_version = cs->version;
			NX_LOG("gfx caps: version 0x%08x flags 0x%x -> h264=%s", cs->version, cs->flags,
			       p->h264 ? "yes" : "no");
			UINT rc = ctx->CapsConfirm(ctx, &pdu);
			if (rc != CHANNEL_RC_OK)
				return rc;
			/* without H.264 the session stays with progressive (nx_session_tick); every version above has that */
			p->gfx_ready = TRUE;
			if (p->sess)
				nx_session_peer_ready(p->sess, p);
			else if (p->waiting)
				p->wait_check = p->wait_shown = 0; /* show the message now */
			return CHANNEL_RC_OK;
		}
	}
	NX_ERR("no supported RDPGFX caps version offered");
	return CHANNEL_RC_UNSUPPORTED_VERSION;
}

static UINT on_frame_ack(RdpgfxServerContext *ctx, const RDPGFX_FRAME_ACKNOWLEDGE_PDU *ack)
{
	struct nx_peer *p = ctx->custom;
	bool suspended = ack->queueDepth == SUSPEND_FRAME_ACKNOWLEDGEMENT;
	if (p->ack_suspended && !suspended)
		nx_link_forget(&p->link); /* the frames sent meanwhile are never acknowledged */
	p->ack_suspended = suspended;
	p->last_ack = ack->frameId;
	nx_link_acked(&p->link, ack->frameId);
	uint64_t t = p->sent_us[ack->frameId % 64];
	if (t) {
		p->acks++;
		p->ack_us += nx_now_us() - t;
	}
	if (p->sess)
		nx_session_kick(p->sess);
	return CHANNEL_RC_OK;
}

static UINT on_qoe_ack(RdpgfxServerContext *ctx, const RDPGFX_QOE_FRAME_ACKNOWLEDGE_PDU *q)
{
	return CHANNEL_RC_OK;
}

uint32_t nx_gfx_inflight(struct nx_peer *p)
{
	if (p->ack_suspended)
		return 0;
	return p->frame_id - p->last_ack;
}

BOOL nx_gfx_open(struct nx_peer *p)
{
	p->gfx = rdpgfx_server_context_new(p->vcm);
	if (!p->gfx)
		return FALSE;
	p->gfx->rdpcontext = &p->ctx;
	p->gfx->custom = p;
	p->gfx->CapsAdvertise = on_caps_advertise;
	p->gfx->FrameAcknowledge = on_frame_ack;
	p->gfx->QoeFrameAcknowledge = on_qoe_ack;
	if (!p->gfx->Initialize(p->gfx, TRUE))
		return FALSE;
	if (!p->gfx->Open(p->gfx)) {
		NX_ERR("failed to open RDPGFX channel");
		return FALSE;
	}
	p->gfx_opened = TRUE;
	return TRUE;
}

void nx_gfx_close(struct nx_peer *p)
{
	if (!p->gfx)
		return;
	if (p->gfx_opened)
		(void)p->gfx->Close(p->gfx);
	rdpgfx_server_context_free(p->gfx);
	p->gfx = NULL;
	p->gfx_opened = p->gfx_ready = FALSE;
}

/* ResetGraphics for the session layout + one surface per monitor at its desktop origin */
BOOL nx_gfx_reset(struct nx_peer *p)
{
	struct nx_session *s = p->sess;
	if (!s || !p->gfx_ready || s->nmons == 0)
		return FALSE;
	MONITOR_DEF mons[NX_MAX_MONS];
	for (int i = 0; i < s->nmons; i++) {
		const struct nx_layout_mon *l = &s->mons[i].l;
		mons[i] = (MONITOR_DEF){ l->x, l->y, l->x + l->w - 1, l->y + l->h - 1, i == 0 ? MONITOR_PRIMARY : 0 };
	}
	for (int i = 0; i < NX_MAX_MONS; i++)
		if (p->surface_ids[i]) {
			RDPGFX_DELETE_SURFACE_PDU del = { p->surface_ids[i] };
			(void)p->gfx->DeleteSurface(p->gfx, &del);
			p->surface_ids[i] = 0;
		}
	RDPGFX_RESET_GRAPHICS_PDU reset = { (UINT32)s->layout.w, (UINT32)s->layout.h,
		                            (UINT32)s->nmons, mons };
	if (p->gfx->ResetGraphics(p->gfx, &reset) != CHANNEL_RC_OK)
		return FALSE;
	for (int i = 0; i < s->nmons; i++) {
		const struct nx_layout_mon *l = &s->mons[i].l;
		uint16_t id = ++p->next_surface;
		RDPGFX_CREATE_SURFACE_PDU cs = { .surfaceId = id, .width = (UINT16)l->w,
			                         .height = (UINT16)l->h,
			                         .pixelFormat = GFX_PIXEL_FORMAT_XRGB_8888 };
		if (p->gfx->CreateSurface(p->gfx, &cs) != CHANNEL_RC_OK)
			return FALSE;
		RDPGFX_MAP_SURFACE_TO_OUTPUT_PDU map = { .surfaceId = id, .outputOriginX = (UINT32)l->x,
			                                 .outputOriginY = (UINT32)l->y };
		if (p->gfx->MapSurfaceToOutput(p->gfx, &map) != CHANNEL_RC_OK)
			return FALSE;
		p->surface_ids[i] = id;
		p->need_idr[i] = TRUE;
	}
	p->layout_serial = s->layout_serial;
	NX_LOG("peer %s: graphics reset to %dx%d, %d surface(s)", p->ctx.peer->hostname, s->layout.w,
	       s->layout.h, s->nmons);
	return TRUE;
}

BOOL nx_gfx_wait_surface(struct nx_peer *p, int w, int h)
{
	MONITOR_DEF mons[NX_MAX_MONS];
	for (int i = 0; i < p->want.n; i++) {
		const struct nx_layout_mon *l = &p->want.m[i];
		mons[i] = (MONITOR_DEF){ l->x, l->y, l->x + l->w - 1, l->y + l->h - 1, i == 0 ? MONITOR_PRIMARY : 0 };
	}
	RDPGFX_RESET_GRAPHICS_PDU reset = { (UINT32)p->want.w, (UINT32)p->want.h, (UINT32)p->want.n, mons };
	uint16_t id = ++p->next_surface;
	RDPGFX_CREATE_SURFACE_PDU cs = { .surfaceId = id, .width = (UINT16)w, .height = (UINT16)h,
		                         .pixelFormat = GFX_PIXEL_FORMAT_XRGB_8888 };
	RDPGFX_MAP_SURFACE_TO_OUTPUT_PDU map = { .surfaceId = id, .outputOriginX = (UINT32)p->want.m[0].x,
		                                 .outputOriginY = (UINT32)p->want.m[0].y };
	if (p->gfx->ResetGraphics(p->gfx, &reset) != CHANNEL_RC_OK || p->gfx->CreateSurface(p->gfx, &cs) != CHANNEL_RC_OK ||
	    p->gfx->MapSurfaceToOutput(p->gfx, &map) != CHANNEL_RC_OK)
		return FALSE;
	p->surface_ids[0] = id;
	return TRUE;
}

static UINT32 gfx_timestamp(void)
{
	SYSTEMTIME t;
	GetLocalTime(&t);
	return ((UINT32)t.wHour << 22) | ((UINT32)t.wMinute << 16) | ((UINT32)t.wSecond << 10) |
	       t.wMilliseconds;
}

BOOL nx_gfx_send_avc420(struct nx_peer *p, int mon, uint8_t *data, size_t len,
                        const struct nx_rect *rects, int nrects)
{
	const struct nx_layout_mon *l = &p->sess->mons[mon].l;
	RECTANGLE_16 rr[NX_MAX_DAMAGE];
	RDPGFX_H264_QUANT_QUALITY qq[NX_MAX_DAMAGE];
	int n = 0;
	for (int i = 0; i < nrects && n < NX_MAX_DAMAGE; i++) {
		int x0 = rects[i].x < 0 ? 0 : rects[i].x, y0 = rects[i].y < 0 ? 0 : rects[i].y;
		int x1 = rects[i].x + rects[i].w, y1 = rects[i].y + rects[i].h;
		if (x1 > l->w) x1 = l->w;
		if (y1 > l->h) y1 = l->h;
		if (x1 <= x0 || y1 <= y0)
			continue;
		rr[n] = (RECTANGLE_16){ (UINT16)x0, (UINT16)y0, (UINT16)x1, (UINT16)y1 };
		qq[n] = (RDPGFX_H264_QUANT_QUALITY){ .qpVal = 22, .qualityVal = 100, .qp = 22 };
		n++;
	}
	if (n == 0) {
		rr[0] = (RECTANGLE_16){ 0, 0, (UINT16)l->w, (UINT16)l->h };
		qq[0] = (RDPGFX_H264_QUANT_QUALITY){ .qpVal = 22, .qualityVal = 100, .qp = 22 };
		n = 1;
	}
	RDPGFX_AVC420_BITMAP_STREAM avc = { .meta = { (UINT32)n, rr, qq }, .length = (UINT32)len,
		                            .data = data };
	RDPGFX_SURFACE_COMMAND cmd = { .surfaceId = p->surface_ids[mon], .codecId = RDPGFX_CODECID_AVC420,
		                       .format = PIXEL_FORMAT_BGRX32, .right = (UINT32)l->w,
		                       .bottom = (UINT32)l->h, .width = (UINT32)l->w,
		                       .height = (UINT32)l->h, .extra = &avc };
	p->frame_id++;
	RDPGFX_START_FRAME_PDU start = { gfx_timestamp(), p->frame_id };
	RDPGFX_END_FRAME_PDU end = { p->frame_id };
	UINT rc = p->gfx->SurfaceFrameCommand(p->gfx, &cmd, &start, &end);
	p->sent_us[p->frame_id % 64] = nx_now_us();
	nx_link_sent(&p->link, p->frame_id, (uint32_t)len);
	if (rc != CHANNEL_RC_OK) {
		NX_ERR("SurfaceFrameCommand failed: %u", rc);
		return FALSE;
	}
	return TRUE;
}

BOOL nx_gfx_send_progressive(struct nx_peer *p, int mon, uint8_t *data, uint32_t len,
                             const struct nx_rect *box)
{
	if (!p->surface_ids[mon])
		return TRUE;
	RDPGFX_SURFACE_COMMAND cmd = { .surfaceId = p->surface_ids[mon], .codecId = RDPGFX_CODECID_CAPROGRESSIVE,
		                       .format = PIXEL_FORMAT_BGRX32, .left = (UINT32)box->x, .top = (UINT32)box->y,
		                       .right = (UINT32)(box->x + box->w), .bottom = (UINT32)(box->y + box->h),
		                       .width = (UINT32)box->w, .height = (UINT32)box->h, .length = len,
		                       .data = data };
	p->frame_id++;
	RDPGFX_START_FRAME_PDU start = { gfx_timestamp(), p->frame_id };
	RDPGFX_END_FRAME_PDU end = { p->frame_id };
	UINT rc = p->gfx->SurfaceFrameCommand(p->gfx, &cmd, &start, &end);
	p->sent_us[p->frame_id % 64] = nx_now_us();
	nx_link_sent(&p->link, p->frame_id, len);
	return rc == CHANNEL_RC_OK;
}

/* one RDPGFX frame of lossless planar tiles */
BOOL nx_gfx_send_planar(struct nx_peer *p, int mon, int n, const struct nx_rect *rects,
                        uint8_t *const *datas, const uint32_t *lens)
{
	if (!p->surface_ids[mon] || n <= 0)
		return TRUE;
	p->frame_id++;
	RDPGFX_START_FRAME_PDU start = { gfx_timestamp(), p->frame_id };
	RDPGFX_END_FRAME_PDU end = { p->frame_id };
	if (p->gfx->StartFrame(p->gfx, &start) != CHANNEL_RC_OK)
		return FALSE;
	for (int i = 0; i < n; i++) {
		RDPGFX_SURFACE_COMMAND cmd = { .surfaceId = p->surface_ids[mon], .codecId = RDPGFX_CODECID_PLANAR,
			                       .format = PIXEL_FORMAT_BGRX32, .left = (UINT32)rects[i].x,
			                       .top = (UINT32)rects[i].y, .right = (UINT32)(rects[i].x + rects[i].w),
			                       .bottom = (UINT32)(rects[i].y + rects[i].h), .width = (UINT32)rects[i].w,
			                       .height = (UINT32)rects[i].h, .length = lens[i], .data = datas[i] };
		if (p->gfx->SurfaceCommand(p->gfx, &cmd) != CHANNEL_RC_OK)
			return FALSE;
	}
	if (p->gfx->EndFrame(p->gfx, &end) != CHANNEL_RC_OK)
		return FALSE;
	p->sent_us[p->frame_id % 64] = nx_now_us();
	uint32_t total = 0;
	for (int i = 0; i < n; i++)
		total += lens[i];
	nx_link_sent(&p->link, p->frame_id, total);
	return TRUE;
}
