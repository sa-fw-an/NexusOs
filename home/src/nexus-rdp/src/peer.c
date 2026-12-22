/* nexus-rdp: one RDP connection: settings, auth, activation, channels, input forwarding */
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <freerdp/channels/drdynvc.h>
#include <freerdp/channels/wtsvc.h>
#include <freerdp/crypto/certificate.h>
#include <freerdp/crypto/privatekey.h>
#include <freerdp/settings.h>
#include <freerdp/pointer.h>
#include <freerdp/autodetect.h>
#include <freerdp/heartbeat.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <sys/socket.h>
#include <winpr/wtsapi.h>
#include "auth.h"
#include "channels.h"
#include "input.h"
#include "peer.h"


static struct nx_peer *P(rdpContext *c) { return (struct nx_peer *)c; }
static struct nx_input *IN(rdpInput *i)
{
	struct nx_peer *p = P(i->context);
	return p->sess ? p->sess->in : NULL;
}

/* ---------- called by the session ---------- */
bool nx_peer_can_send(struct nx_peer *p)
{
	return nx_link_can_send(&p->link, nx_gfx_inflight(p), p->srv->cfg.fps);
}

/* ---------- network auto-detect (MS-RDPBCGR 2.2.14) ---------- */
#define PING_INTERVAL_US 250000
#define NETCHAR_INTERVAL_US 1000000
#define PING_SEQ_BASE 0x100 /* our RTT sequence numbers: 0x100..0x10f */

static BOOL on_rtt_response(rdpAutoDetect *ad, RDP_TRANSPORT_TYPE t, UINT16 seq)
{
	struct nx_peer *p = P(ad->context);
	if (seq < PING_SEQ_BASE || seq >= PING_SEQ_BASE + 16)
		return TRUE; /* connect-time probe from FreeRDP itself */
	uint64_t sent = p->link.ping_sent[seq - PING_SEQ_BASE];
	if (sent) {
		p->link.ping_sent[seq - PING_SEQ_BASE] = 0;
		p->link.pongs++;
		/* pings share the TCP stream with video: one sent behind a queue measures the queue,
		 * which is still the right average RTT; base RTT is a min over 30 s anyway */
		nx_link_rtt(&p->link, nx_now_us() - sent, true);
	}
	return TRUE;
}

#define HEARTBEAT_US 10000000
void nx_peer_net_tick(struct nx_peer *p)
{
	rdpAutoDetect *ad = p->ctx.autodetect;
	uint64_t t = nx_now_us();
	/* MS-RDPBCGR 2.2.16.1 Heartbeat: keeps idle sessions alive through NAT/tunnel idle
	 * timeouts and lets mstsc detect a dead link (warn after 3 missed, auto-reconnect after 6) */
	if (p->activated && p->ctx.peer && t - p->last_heartbeat >= HEARTBEAT_US) {
		p->last_heartbeat = t;
		if (freerdp_settings_get_bool(p->ctx.settings, FreeRDP_SupportHeartbeatPdu))
			(void)freerdp_heartbeat_send_heartbeat_pdu(p->ctx.peer, 10, 3, 6);
	}
	if (!p->activated || !ad || !freerdp_settings_get_bool(p->ctx.settings, FreeRDP_NetworkAutoDetect))
		return;
	uint64_t now = nx_now_us();
	if (now - p->link.last_ping >= PING_INTERVAL_US && ad->RTTMeasureRequest) {
		uint16_t i = (uint16_t)(p->link.ping_seq++ % 16);
		p->link.ping_sent[i] = now;
		p->link.last_ping = now;
		p->link.pings++;
		(void)ad->RTTMeasureRequest(ad, RDP_TRANSPORT_TCP, (UINT16)(PING_SEQ_BASE + i));
	}
	/* tell the client what we measured (its connection-quality display uses this) */
	if (now - p->link.last_netchar >= NETCHAR_INTERVAL_US && p->link.have_ping_rtt &&
	    ad->NetworkCharacteristicsResult) {
		rdpNetworkCharacteristicsResult r = { 0 };
		r.baseRTT = (UINT32)(p->link.base_rtt / 1000);
		r.averageRTT = (UINT32)(p->link.avg_rtt / 1000);
		r.bandwidth = (UINT32)(p->link.bw / 1000);
		r.type = r.bandwidth ? RDP_NETCHAR_RESULT_TYPE_BASE_RTT_BW_AVG_RTT : RDP_NETCHAR_RESULT_TYPE_BASE_RTT_AVG_RTT;
		(void)ad->NetworkCharacteristicsResult(ad, RDP_TRANSPORT_TCP, (UINT16)(PING_SEQ_BASE + 16), &r);
		p->link.last_netchar = now;
	}
}

void nx_peer_send_frame(struct nx_peer *p, int mon, uint8_t *data, size_t len, bool idr,
                        const struct nx_rect *rects, int nrects)
{
	if (!p->surface_ids[mon])
		return;
	nx_gfx_send_avc420(p, mon, data, len, rects, nrects);
}

void nx_peer_send_cursor(struct nx_peer *p)
{
	if (!p->activated || !p->sess)
		return;
	if (p->srv->cfg.paint_cursor) { /* cursor is in the video: hide the client's own pointer */
		if (!p->cursor_hidden) {
			POINTER_SYSTEM_UPDATE sys = { SYSPTR_NULL };
			(void)p->ctx.update->pointer->PointerSystem(&p->ctx, &sys);
			p->cursor_hidden = true;
		}
		return;
	}
	if (p->cursor_serial == p->sess->cursor.serial && p->cursor_serial)
		return;
	p->cursor_serial = p->sess->cursor.serial;
	nx_pointer_send(p, &p->sess->cursor);
}

/* ---------- update callbacks ---------- */
static BOOL on_refresh_rect(rdpContext *c, BYTE n, const RECTANGLE_16 *areas)
{
	struct nx_peer *p = P(c);
	for (int i = 0; i < NX_MAX_MONS; i++)
		p->need_idr[i] = true;
	if (p->sess)
		nx_session_kick(p->sess);
	return TRUE;
}
static BOOL on_suppress_output(rdpContext *c, BYTE allow, const RECTANGLE_16 *area)
{
	struct nx_peer *p = P(c);
	p->suppressed = !allow;
	NX_LOG("client %s %s output", c->peer->hostname, allow ? "resumed" : "suppressed");
	/* minimised / hidden client: keys held now would never see their release */
	if (!allow && p->sess)
		nx_input_release_all(p->sess->in, "client suppressed output");
	if (allow)
		on_refresh_rect(c, 0, NULL);
	return TRUE;
}

/* ---------- input callbacks ---------- */
static BOOL on_sync(rdpInput *i, UINT32 flags)
{
	if (IN(i)) nx_input_sync(IN(i), flags);
	return TRUE;
}
static BOOL on_key(rdpInput *i, UINT16 flags, UINT8 code)
{
	if (IN(i)) nx_input_key(IN(i), flags, code);
	return TRUE;
}
static BOOL on_unicode(rdpInput *i, UINT16 flags, UINT16 code)
{
	if (IN(i)) nx_input_unicode(IN(i), flags, code);
	return TRUE;
}
static BOOL on_mouse(rdpInput *i, UINT16 flags, UINT16 x, UINT16 y)
{
	if (IN(i)) nx_input_mouse(IN(i), flags, x, y);
	return TRUE;
}
static BOOL on_extmouse(rdpInput *i, UINT16 flags, UINT16 x, UINT16 y)
{
	if (IN(i)) nx_input_extmouse(IN(i), flags, x, y);
	return TRUE;
}
static BOOL on_relmouse(rdpInput *i, UINT16 flags, INT16 dx, INT16 dy)
{
	if (IN(i)) {
		if (dx || dy)
			nx_input_rel(IN(i), dx, dy);
		if (flags & ~PTR_FLAGS_MOVE)
			nx_input_mouse(IN(i), flags & ~PTR_FLAGS_MOVE, 0, 0);
	}
	return TRUE;
}

/* ---------- connection sequence ---------- */
static void layout_from_settings(rdpSettings *s, struct nx_layout *l)
{
	memset(l, 0, sizeof(*l));
	UINT32 n = freerdp_settings_get_uint32(s, FreeRDP_MonitorCount);
	UINT32 dsf = freerdp_settings_get_uint32(s, FreeRDP_DesktopScaleFactor);
	int prim = -1, other = -1;
	for (UINT32 i = 0; i < n && i < 16; i++) {
		const rdpMonitor *m = freerdp_settings_get_pointer_array(s, FreeRDP_MonitorDefArray, i);
		if (!m)
			continue;
		if (m->is_primary && prim < 0)
			prim = (int)i;
		else if (other < 0)
			other = (int)i;
	}
	if (prim < 0) {
		prim = other;
		other = -1;
		for (UINT32 i = 1; i < n && i < 16 && other < 0; i++)
			other = (int)i;
	}
	int pick[2] = { prim, other };
	for (int k = 0; k < 2; k++) {
		if (pick[k] < 0)
			continue;
		const rdpMonitor *m = freerdp_settings_get_pointer_array(s, FreeRDP_MonitorDefArray, (size_t)pick[k]);
		unsigned sc = m->attributes.desktopScaleFactor ? m->attributes.desktopScaleFactor : dsf;
		l->m[l->n++] = (struct nx_layout_mon){ m->x, m->y, m->width, m->height, sc, k == 0 };
	}
	if (l->n == 0) {
		l->n = 1;
		l->m[0] = (struct nx_layout_mon){ 0, 0, (int)freerdp_settings_get_uint32(s, FreeRDP_DesktopWidth),
			                          (int)freerdp_settings_get_uint32(s, FreeRDP_DesktopHeight), dsf, true };
	}
	nx_layout_normalize(l);
	const char *test = getenv("NX_TEST_LAYOUT"); /* dev: override the client's layout */
	if (test)
		nx_layout_parse(test, l);
}

static BOOL on_capabilities(freerdp_peer *client)
{
	rdpSettings *s = client->context->settings;
	struct nx_layout l;
	layout_from_settings(s, &l);
	freerdp_settings_set_uint32(s, FreeRDP_DesktopWidth, (UINT32)l.w);
	freerdp_settings_set_uint32(s, FreeRDP_DesktopHeight, (UINT32)l.h);
	return TRUE;
}

static BOOL on_logon(freerdp_peer *client, const SEC_WINNT_AUTH_IDENTITY *id, BOOL automatic)
{
	if (automatic) /* called after a successful NLA exchange */
		P(client->context)->authenticated = true;
	return TRUE; /* credentials (if any) land in settings Username/Password */
}

static BOOL on_post_connect(freerdp_peer *client)
{
	struct nx_peer *p = P(client->context);
	struct nx_server *srv = p->srv;
	rdpSettings *s = client->context->settings;

	/* HYBRID (CredSSP) or HYBRID_EX (CredSSP + early user auth, what mstsc picks) */
	bool nla = freerdp_settings_get_bool(s, FreeRDP_NlaSecurity) ||
	           freerdp_settings_get_bool(s, FreeRDP_ExtSecurity);
	const char *user = freerdp_settings_get_string(s, FreeRDP_Username);
	NX_LOG("client %s: user=%s security=%s gfx=%d disp=%d monitors=%u size=%ux%u scale=%u%% kbd=0x%08x",
	       client->hostname, user ? user : "-", nla ? "NLA" : "TLS",
	       freerdp_settings_get_bool(s, FreeRDP_SupportGraphicsPipeline),
	       freerdp_settings_get_bool(s, FreeRDP_SupportDisplayControl),
	       freerdp_settings_get_uint32(s, FreeRDP_MonitorCount),
	       freerdp_settings_get_uint32(s, FreeRDP_DesktopWidth),
	       freerdp_settings_get_uint32(s, FreeRDP_DesktopHeight),
	       freerdp_settings_get_uint32(s, FreeRDP_DesktopScaleFactor),
	       freerdp_settings_get_uint32(s, FreeRDP_KeyboardLayout));
	NX_LOG("client %s: colour depth %u bpp, connection type %u, perf flags 0x%x", client->hostname,
	       freerdp_settings_get_uint32(s, FreeRDP_ColorDepth),
	       freerdp_settings_get_uint32(s, FreeRDP_ConnectionType),
	       freerdp_settings_get_uint32(s, FreeRDP_PerformanceFlags));

	if (!nla) {
		const char *pass = freerdp_settings_get_string(s, FreeRDP_Password);
		if (!srv->cfg.allow_tls_pam || !nx_auth_pam(user, pass)) {
			NX_ERR("authentication failed for '%s' from %s", user ? user : "", client->hostname);
			nx_auth_result(client->hostname, false);
			p->authenticated = true; /* counted already */
			freerdp_set_error_info(client->context->rdp, ERRINFO_SERVER_INSUFFICIENT_PRIVILEGES);
			return FALSE;
		}
	}
	p->authenticated = true;
	nx_auth_result(client->hostname, true);
	if (!freerdp_settings_get_bool(s, FreeRDP_SupportGraphicsPipeline)) {
		NX_ERR("client has no graphics pipeline (RDPGFX); not supported");
		return FALSE;
	}
	p->ptr_cache_size = freerdp_settings_get_uint32(s, FreeRDP_PointerCacheSize);
	if (!p->ptr_cache_size)
		p->ptr_cache_size = freerdp_settings_get_uint32(s, FreeRDP_ColorPointerCacheSize);
	p->large_ptr = freerdp_settings_get_uint32(s, FreeRDP_LargePointerFlag) != 0;

	struct nx_layout l;
	layout_from_settings(s, &l);
	p->sess = nx_session_attach(srv, p, &l, freerdp_settings_get_uint32(s, FreeRDP_KeyboardLayout));
	if (!p->sess)
		return FALSE;
	/* the session may already have a different layout (another client): tell this one */
	freerdp_settings_set_uint32(s, FreeRDP_DesktopWidth, (UINT32)p->sess->layout.w);
	freerdp_settings_set_uint32(s, FreeRDP_DesktopHeight, (UINT32)p->sess->layout.h);
	return TRUE;
}

static BOOL on_activate(freerdp_peer *client)
{
	struct nx_peer *p = P(client->context);
	p->activated = TRUE;
	p->cursor_serial = 0;
	/* (re)activation, e.g. after a Deactivate-All for a resize or a reconnect: start with no keys held */
	if (p->sess)
		nx_input_release_all(p->sess->in, "client (re)activated");
	NX_LOG("client %s activated", client->hostname);
	return TRUE;
}

/* ---------- context ---------- */
static BOOL ctx_new(freerdp_peer *client, rdpContext *c)
{
	struct nx_peer *p = P(c);
	p->srv = client->ContextExtra;
	p->connected_us = nx_now_us();
	nx_link_init(&p->link);
	p->vcm = WTSOpenServerA((LPSTR)c);
	return p->vcm && p->vcm != INVALID_HANDLE_VALUE;
}

static void ctx_free(freerdp_peer *client, rdpContext *c)
{
	struct nx_peer *p = P(c);
	nx_channels_close(p);
	nx_disp_close(p);
	nx_gfx_close(p);
	if (p->sess)
		nx_session_detach(p->sess, p);
	p->sess = NULL;
	if (p->vcm && p->vcm != INVALID_HANDLE_VALUE)
		WTSCloseServer(p->vcm);
	for (int i = 0; i < NX_MAX_MONS; i++)
		free(p->stale[i]);
}

static BOOL setup_settings(struct nx_server *srv, rdpSettings *s)
{
	rdpCertificate *cert = freerdp_certificate_new_from_file(srv->cfg.cert);
	rdpPrivateKey *key = freerdp_key_new_from_file_enc(srv->cfg.key, NULL);
	if (!cert || !key) {
		NX_ERR("cannot load TLS cert/key %s %s", srv->cfg.cert, srv->cfg.key);
		return FALSE;
	}
	BOOL ok = freerdp_settings_set_pointer_len(s, FreeRDP_RdpServerCertificate, cert, 1) &&
	          freerdp_settings_set_pointer_len(s, FreeRDP_RdpServerRsaKey, key, 1) &&
	          freerdp_settings_set_bool(s, FreeRDP_RdpSecurity, FALSE) &&
	          freerdp_settings_set_bool(s, FreeRDP_TlsSecurity, srv->cfg.allow_tls_pam) &&
	          freerdp_settings_set_bool(s, FreeRDP_NlaSecurity, srv->cfg.nla) &&
	          freerdp_settings_set_uint32(s, FreeRDP_ColorDepth, 32) &&
	          freerdp_settings_set_bool(s, FreeRDP_SupportGraphicsPipeline, TRUE) &&
	          freerdp_settings_set_bool(s, FreeRDP_GfxH264, TRUE) &&
	          freerdp_settings_set_bool(s, FreeRDP_GfxAVC444, FALSE) &&
	          freerdp_settings_set_bool(s, FreeRDP_GfxAVC444v2, FALSE) &&
	          freerdp_settings_set_bool(s, FreeRDP_RemoteFxCodec, FALSE) &&
	          freerdp_settings_set_bool(s, FreeRDP_NSCodec, FALSE) &&
	          freerdp_settings_set_bool(s, FreeRDP_RefreshRect, TRUE) &&
	          freerdp_settings_set_bool(s, FreeRDP_SuppressOutput, TRUE) &&
	          freerdp_settings_set_bool(s, FreeRDP_FrameMarkerCommandEnabled, TRUE) &&
	          freerdp_settings_set_bool(s, FreeRDP_SurfaceFrameMarkerEnabled, TRUE) &&
	          freerdp_settings_set_bool(s, FreeRDP_UnicodeInput, TRUE) &&
	          freerdp_settings_set_bool(s, FreeRDP_HasHorizontalWheel, TRUE) &&
	          freerdp_settings_set_bool(s, FreeRDP_HasExtendedMouseEvent, TRUE) &&
	          freerdp_settings_set_bool(s, FreeRDP_HasRelativeMouseEvent, TRUE) &&
	          freerdp_settings_set_bool(s, FreeRDP_SupportMonitorLayoutPdu, TRUE) &&
	          freerdp_settings_set_bool(s, FreeRDP_SupportDisplayControl, TRUE) &&
	          freerdp_settings_set_bool(s, FreeRDP_SupportMultitransport, FALSE) &&
	          freerdp_settings_set_bool(s, FreeRDP_NetworkAutoDetect, TRUE) &&
	          freerdp_settings_set_uint32(s, FreeRDP_PointerCacheSize, 32) &&
	          freerdp_settings_set_uint32(s, FreeRDP_ColorPointerCacheSize, 32) &&
	          freerdp_settings_set_uint32(s, FreeRDP_LargePointerFlag, 0x0003) &&
	          freerdp_settings_set_bool(s, FreeRDP_AudioPlayback, srv->cfg.audio) &&
	          freerdp_settings_set_bool(s, FreeRDP_AudioCapture, srv->cfg.mic);
	if (ok && srv->cfg.nla)
		ok = freerdp_settings_set_string(s, FreeRDP_NtlmSamFile, srv->cfg.sam);
	return ok;
}

/* LAN-only by default: loopback, RFC1918, link-local, IPv6 ULA */
static bool is_lan(const char *ip)
{
	if (!ip)
		return false;
	if (!strncmp(ip, "::ffff:", 7))
		ip += 7;
	unsigned a, b;
	if (sscanf(ip, "%u.%u.", &a, &b) == 2)
		return a == 127 || a == 10 || (a == 192 && b == 168) || (a == 172 && b >= 16 && b <= 31) ||
		       (a == 169 && b == 254);
	return !strcmp(ip, "::1") || !strncasecmp(ip, "fe80:", 5) || !strncasecmp(ip, "fc", 2) ||
	       !strncasecmp(ip, "fd", 2) || !strcmp(ip, "localhost");
}

/* Admission control, checked right after accept() and before TLS, so a refused attempt costs
 * one accept()+close() and never a handshake or a headless output.
 *  - storm guard: at most NX_ACCEPT_WINDOW admitted connections per 30 s and NX_MAX_UNAUTH
 *    unauthenticated ones at a time (the OpenSSH MaxStartups idea);
 *  - settle gate: a connection that would start a new desktop session (= create headless
 *    the 1-min load is <= settle_load and the last output create/remove is cooldown_sec old.
 *    A client inside the reconnect grace period reuses the outputs and skips the gate. */
static const char *admission(struct nx_server *srv)
{
	static char why[128];
	uint64_t now = nx_now_us();
	uint64_t oldest = srv->accept_t[srv->accept_i % NX_ACCEPT_WINDOW];
	if (oldest && now - oldest < NX_ACCEPT_WINDOW_US) {
		snprintf(why, sizeof(why), "connection storm (%d connections in %llu s)", NX_ACCEPT_WINDOW,
		         (unsigned long long)((now - oldest) / 1000000));
		return why;
	}
	int unauth = 0;
	for (int i = 0; i < srv->npeers; i++)
		if (srv->peers[i]->context && !P(srv->peers[i]->context)->authenticated)
			unauth++;
	if (unauth >= NX_MAX_UNAUTH) {
		snprintf(why, sizeof(why), "%d connections still authenticating", unauth);
		return why;
	}
	if (srv->session)
		return NULL; /* outputs exist (active or in grace): nothing expensive to do */
	double up = 1e9, load = 0;
	FILE *f = fopen("/proc/uptime", "r");
	if (f) {
		if (fscanf(f, "%lf", &up) != 1)
			up = 1e9;
		fclose(f);
	}
	if ((f = fopen("/proc/loadavg", "r"))) {
		if (fscanf(f, "%lf", &load) != 1)
			load = 0;
		fclose(f);
	}
	if (up < srv->cfg.settle_sec) {
		snprintf(why, sizeof(why), "system still settling (uptime %.0f s < %d s)", up, srv->cfg.settle_sec);
		return why;
	}
	if (load > srv->cfg.settle_load) {
		snprintf(why, sizeof(why), "system busy (load %.2f > %.2f)", load, srv->cfg.settle_load);
		return why;
	}
	if (srv->last_output_op_us && now - srv->last_output_op_us < (uint64_t)srv->cfg.output_cooldown_sec * 1000000) {
		snprintf(why, sizeof(why), "virtual monitors changed %llu s ago (cooldown %d s)",
		         (unsigned long long)((now - srv->last_output_op_us) / 1000000), srv->cfg.output_cooldown_sec);
		return why;
	}
	return NULL;
}

BOOL nx_peer_accepted(freerdp_listener *l, freerdp_peer *client)
{
	struct nx_server *srv = l->info;
	if (!srv->cfg.allow_wan && !is_lan(client->hostname)) {
		NX_LOG("rejecting non-LAN client %s (use --allow-wan)", client->hostname);
		freerdp_peer_free(client);
		return TRUE;
	}
	const char *why = admission(srv);
	if (why) {
		/* log the first refusal of a burst and then every 20th: a storm must not flood the journal */
		if (srv->rejected++ % 20 == 0)
			NX_LOG("refusing %s: %s (%u refused so far)", client->hostname, why, srv->rejected);
		freerdp_peer_free(client);
		return TRUE;
	}
	if (!nx_auth_allowed(client->hostname)) {
		freerdp_peer_free(client);
		return TRUE;
	}
	if (srv->npeers >= NX_MAX_PEERS) {
		NX_LOG("rejecting %s: %d clients already connected", client->hostname, srv->npeers);
		freerdp_peer_free(client);
		return TRUE;
	}
	client->ContextSize = sizeof(struct nx_peer);
	client->ContextNew = ctx_new;
	client->ContextFree = ctx_free;
	client->ContextExtra = srv;
	if (!freerdp_peer_context_new(client)) {
		freerdp_peer_free(client);
		return FALSE;
	}
	if (!setup_settings(srv, client->context->settings))
		goto fail;
	if (client->context->autodetect)
		client->context->autodetect->RTTMeasureResponse = on_rtt_response;
	if (client->sockfd >= 0) { /* detect dead peers (and keep NAT state) even when idle */
		int on = 1, idle = 15, intvl = 5, cnt = 4;
		(void)setsockopt(client->sockfd, SOL_SOCKET, SO_KEEPALIVE, &on, sizeof(on));
		(void)setsockopt(client->sockfd, IPPROTO_TCP, TCP_KEEPIDLE, &idle, sizeof(idle));
		(void)setsockopt(client->sockfd, IPPROTO_TCP, TCP_KEEPINTVL, &intvl, sizeof(intvl));
		(void)setsockopt(client->sockfd, IPPROTO_TCP, TCP_KEEPCNT, &cnt, sizeof(cnt));
	}
	client->Capabilities = on_capabilities;
	client->PostConnect = on_post_connect;
	client->Activate = on_activate;
	client->Logon = on_logon;
	rdpInput *in = client->context->input;
	in->SynchronizeEvent = on_sync;
	in->KeyboardEvent = on_key;
	in->UnicodeKeyboardEvent = on_unicode;
	in->MouseEvent = on_mouse;
	in->ExtendedMouseEvent = on_extmouse;
	in->RelMouseEvent = on_relmouse;
	rdpUpdate *up = client->context->update;
	up->RefreshRect = on_refresh_rect;
	up->SuppressOutput = on_suppress_output;
	if (!client->Initialize(client))
		goto fail;
	NX_LOG("incoming connection from %s", client->hostname);
	srv->accept_t[srv->accept_i++ % NX_ACCEPT_WINDOW] = nx_now_us();
	srv->rejected = 0;
	srv->peers[srv->npeers++] = client;
	return TRUE;
fail:
	freerdp_peer_context_free(client);
	freerdp_peer_free(client);
	return FALSE;
}

DWORD nx_peer_handles(freerdp_peer *client, HANDLE *h, DWORD max)
{
	struct nx_peer *p = P(client->context);
	DWORD n = client->GetEventHandles(client, h, max);
	if (n == 0)
		return 0;
	h[n++] = WTSVirtualChannelManagerGetEventHandle(p->vcm);
	if (p->gfx) {
		HANDLE g = rdpgfx_server_get_event_handle(p->gfx);
		if (g)
			h[n++] = g;
	}
	n += nx_channels_handles(p, &h[n], max - n);
	return n;
}

BOOL nx_peer_check(freerdp_peer *client)
{
	struct nx_peer *p = P(client->context);
	if (!client->CheckFileDescriptor(client))
		return FALSE;
	if (p->activated && WTSVirtualChannelManagerIsChannelJoined(p->vcm, DRDYNVC_SVC_CHANNEL_NAME)) {
		switch (WTSVirtualChannelManagerGetDrdynvcState(p->vcm)) {
		case DRDYNVC_STATE_NONE:
			if (!WTSVirtualChannelManagerCheckFileDescriptor(p->vcm))
				return FALSE;
			break;
		case DRDYNVC_STATE_READY:
			if (!p->gfx && !nx_gfx_open(p))
				return FALSE;
			if (!p->disp && !p->disp_opened &&
			    freerdp_settings_get_bool(client->context->settings, FreeRDP_SupportDisplayControl)) {
				p->disp_opened = TRUE; /* try once */
				nx_disp_open(p);
			}
			nx_channels_dynvc_ready(p);
			break;
		default:
			break;
		}
	}
	if (p->activated)
		nx_channels_activated(p);
	if (WaitForSingleObject(WTSVirtualChannelManagerGetEventHandle(p->vcm), 0) == WAIT_OBJECT_0)
		if (!WTSVirtualChannelManagerCheckFileDescriptor(p->vcm))
			return FALSE;
	if (p->gfx) {
		HANDLE g = rdpgfx_server_get_event_handle(p->gfx);
		if (g && WaitForSingleObject(g, 0) == WAIT_OBJECT_0)
			if (rdpgfx_server_handle_messages(p->gfx) != CHANNEL_RC_OK)
				return FALSE;
	}
	return nx_channels_check(p);
}

void nx_peer_close(freerdp_peer *client)
{
	struct nx_peer *p = P(client->context);
	struct nx_server *srv = p->srv;
	NX_LOG("client %s disconnected", client->hostname);
	/* a connection that never authenticated counts as a failed attempt (NLA failures end
	 * inside FreeRDP before PostConnect) unless it was a quick probe with no data */
	/* mstsc often drops its first connection right after a successful CredSSP exchange:
	 * a plain transport reset is not a password failure */
	UINT32 err = freerdp_get_last_error(client->context);
	if (!p->authenticated && nx_now_us() - p->connected_us > 300000 &&
	    err != FREERDP_ERROR_CONNECT_TRANSPORT_FAILED)
		nx_auth_result(client->hostname, false);
	int j = 0;
	for (int i = 0; i < srv->npeers; i++)
		if (srv->peers[i] != client)
			srv->peers[j++] = srv->peers[i];
	srv->npeers = j;
	client->Disconnect(client);
	freerdp_peer_context_free(client);
	freerdp_peer_free(client);
}
