/* nexus-rdp: DISP (MS-RDPEDISP) dynamic monitor layout -> session (resize, 1-2 monitors) */
#include <freerdp/server/disp.h>
#include "peer.h"

static UINT on_layout(DispServerContext *ctx, const DISPLAY_CONTROL_MONITOR_LAYOUT_PDU *pdu)
{
	struct nx_peer *p = ctx->custom;
	struct nx_layout l = { 0 };
	int prim = -1, other = -1;
	for (UINT32 i = 0; i < pdu->NumMonitors && i < 16; i++) {
		if ((pdu->Monitors[i].Flags & DISPLAY_CONTROL_MONITOR_PRIMARY) && prim < 0)
			prim = (int)i;
		else if (other < 0)
			other = (int)i;
	}
	if (prim < 0) {
		prim = other;
		other = -1;
		for (UINT32 i = 1; i < pdu->NumMonitors && i < 16 && other < 0; i++)
			other = (int)i;
	}
	int pick[2] = { prim, other };
	for (int k = 0; k < 2; k++) {
		if (pick[k] < 0)
			continue;
		const DISPLAY_CONTROL_MONITOR_LAYOUT *m = &pdu->Monitors[pick[k]];
		l.m[l.n++] = (struct nx_layout_mon){ m->Left, m->Top, (int)m->Width, (int)m->Height,
			                             m->DesktopScaleFactor, k == 0 };
	}
	nx_layout_normalize(&l);
	NX_LOG("DISP layout from %s: %u monitor(s) -> %dx%d", p->ctx.peer->hostname, pdu->NumMonitors,
	       l.w, l.h);
	if (p->sess)
		nx_session_request_layout(p->sess, p, &l);
	else
		p->want = l; /* still waiting for its screens */
	return CHANNEL_RC_OK;
}

BOOL nx_disp_open(struct nx_peer *p)
{
	p->disp = disp_server_context_new(p->vcm);
	if (!p->disp)
		return FALSE;
	p->disp->custom = p;
	p->disp->rdpcontext = &p->ctx;
	p->disp->MaxNumMonitors = NX_MAX_MONS;
	p->disp->MaxMonitorAreaFactorA = 4096;
	p->disp->MaxMonitorAreaFactorB = 2304;
	p->disp->DispMonitorLayout = on_layout;
	if (p->disp->Open(p->disp) != CHANNEL_RC_OK) {
		disp_server_context_free(p->disp);
		p->disp = NULL;
		return FALSE;
	}
	if (p->disp->DisplayControlCaps(p->disp) != CHANNEL_RC_OK)
		NX_ERR("DISP caps failed");
	p->disp_opened = TRUE;
	NX_LOG("DISP channel opened (dynamic resize)");
	return TRUE;
}

void nx_disp_close(struct nx_peer *p)
{
	if (!p->disp)
		return;
	(void)p->disp->Close(p->disp);
	disp_server_context_free(p->disp);
	p->disp = NULL;
}
