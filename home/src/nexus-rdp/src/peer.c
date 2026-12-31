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
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <linux/sockios.h>
#include <winpr/wtsapi.h>
#include "auth.h"
#include "channels.h"
#include "gate.h"
#include "input.h"
#include "peer.h"


static struct nx_peer *P(rdpContext *c) { return (struct nx_peer *)c; }
static struct nx_input *IN(rdpInput *i)
{
	struct nx_peer *p = P(i->context);
	return p->sess ? p->sess->in : NULL;
}

/* ---------- called by the session ---------- */
size_t nx_peer_unsent(const struct nx_peer *p)
{
	int n = 0;
	return p->fd >= 0 && ioctl(p->fd, SIOCOUTQ, &n) == 0 && n > 0 ? (size_t)n : 0;
}

/* FreeRDP blocks in write() when the socket is full, and with it everything else here. So nothing big goes out while
 * the kernel still holds more than the link can carry (a dead or stalled client, or one that does not acknowledge
 * frames), whatever the frame counters say. */
#define UNSENT_SLACK (256 * 1024)
bool nx_peer_can_send(struct nx_peer *p)
{
	if (nx_peer_unsent(p) > nx_link_budget(&p->link) + UNSENT_SLACK)
		return false;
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
	P(client->context)->logon = true; /* TLS (and NLA, if chosen) is complete: the sign-in thread ends */
	if (automatic) /* called after a successful NLA exchange */
		P(client->context)->authenticated = true;
	return TRUE; /* credentials (if any) land in settings Username/Password */
}

static BOOL start_session(struct nx_peer *p)
{
	struct nx_server *srv = p->srv;
	rdpSettings *s = p->ctx.settings;
	if (srv->session && srv->session->npeers >= NX_MAX_PEERS) {
		/* most likely connections of the same person that died without a word: the newest one wins */
		NX_LOG("%d clients already connected: dropping the oldest", srv->session->npeers);
		nx_peer_close(srv->session->peers[0]->ctx.peer);
	}
	p->waiting = false;
	p->sess = nx_session_attach(srv, p, &p->want, p->kbd);
	if (!p->sess)
		return FALSE;
	/* the session may already have a different layout (another client): tell this one */
	freerdp_settings_set_uint32(s, FreeRDP_DesktopWidth, (UINT32)p->sess->layout.w);
	freerdp_settings_set_uint32(s, FreeRDP_DesktopHeight, (UINT32)p->sess->layout.h);
	return TRUE;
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

	layout_from_settings(s, &p->want);
	p->kbd = freerdp_settings_get_uint32(s, FreeRDP_KeyboardLayout);
	int secs;
	const char *why = nx_gate(srv, 0, &secs);
	if (!why)
		return start_session(p);
	/* not refused: the client stays connected and sees why it has to wait (nx_peers_wait_tick) */
	NX_LOG("client %s waits for its screens: %s (%d s)", client->hostname, why, secs);
	p->waiting = true;
	p->wait_since = nx_now_us();
	return TRUE;
}

void nx_peers_wait_tick(struct nx_server *srv)
{
	uint64_t now = nx_now_us();
	for (int i = 0; i < srv->npeers; i++) {
		struct nx_peer *p = P(srv->peers[i]->context);
		if (p->auth_thread || !p->waiting || now - p->wait_check < 1000000)
			continue;
		p->wait_check = now;
		int secs;
		const char *why = nx_gate(srv, now - p->wait_since, &secs);
		if (why) {
			if (why != p->wait_text || now - p->wait_shown > 5000000) {
				p->wait_text = why;
				p->wait_shown = now;
				nx_waitpic_show(p, why, secs);
			}
			continue;
		}
		NX_LOG("client %s waited %.0f s for its screens", srv->peers[i]->hostname, (double)(now - p->wait_since) / 1e6);
		freerdp_peer *client = srv->peers[i];
		if (!start_session(p)) { /* it may have dropped an older client: the places in the array moved */
			nx_peer_close(client);
			return; /* array changed */
		}
		if (p->gfx_ready)
			nx_session_peer_ready(p->sess, p);
		return; /* one per round */
	}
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
	p->fd = -1;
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

/* Admission control, checked right after accept() and before TLS, so a refused attempt costs one accept() + close().
 * Every limit is per address first: a stranger on the network may use up the stranger's share, not the user's. */
static bool in_auth(const struct nx_peer *p) { return p->auth_thread || !p->authenticated; }

static const char *admission(struct nx_server *srv, const char *ip)
{
	static char why[128];
	uint64_t now = nx_now_us();
	int all = 0, mine = 0;
	for (int i = 0; i < NX_ACCEPT_ALL; i++)
		if (srv->accepts[i].t && now - srv->accepts[i].t < NX_ACCEPT_WINDOW_US) {
			all++;
			mine += !strcmp(srv->accepts[i].ip, ip);
		}
	if (mine >= NX_ACCEPT_PER_IP || (all >= NX_ACCEPT_ALL && !nx_auth_known(ip))) {
		snprintf(why, sizeof(why), "too many connections in %llu s (%d from this address, %d in all)",
		         NX_ACCEPT_WINDOW_US / 1000000, mine, all);
		return why;
	}
	int unauth = 0, unauth_mine = 0;
	freerdp_peer *oldest = NULL;
	for (int i = 0; i < srv->npeers; i++) {
		const struct nx_peer *p = P(srv->peers[i]->context);
		if (!in_auth(p))
			continue;
		unauth++;
		unauth_mine += !strcmp(srv->peers[i]->hostname, ip);
		if (!nx_auth_known(srv->peers[i]->hostname) &&
		    (!oldest || p->connected_us < P(oldest->context)->connected_us))
			oldest = srv->peers[i];
	}
	if (unauth_mine >= NX_UNAUTH_PER_IP) {
		snprintf(why, sizeof(why), "%d connections from this address are still signing in", unauth_mine);
		return why;
	}
	if (unauth >= NX_UNAUTH_ALL) { /* sshd's MaxStartups idea: the newcomer may be the user of this computer */
		if (!oldest)
			return "too many connections are still signing in";
		nx_peer_close(oldest);
	}
	return NULL;
}

/* TLS and NLA of one connection. FreeRDP waits in here for the other side (TLS handshake: without any limit), so in
 * the main loop one silent connection from the network would freeze the running session. Everything after the sign-in
 * is non-blocking and stays in the main loop. */
static DWORD WINAPI auth_thread(LPVOID arg)
{
	freerdp_peer *client = arg;
	struct nx_peer *p = P(client->context);
	HANDLE h[16];
	while (!freerdp_shall_disconnect_context(client->context)) {
		DWORD n = client->GetEventHandles(client, h, 15);
		if (!n)
			break;
		h[n++] = freerdp_abort_event(client->context);
		(void)WaitForMultipleObjects(n, h, FALSE, 1000);
		if (!client->CheckFileDescriptor(client))
			break;
		if (p->logon)
			break;
	}
	__atomic_store_n(&p->auth_state, p->logon ? 1 : 2, __ATOMIC_RELEASE);
	(void)SetEvent(p->srv->wake);
	return 0;
}

static void auth_join(struct nx_peer *p)
{
	if (!p->auth_thread)
		return;
	if (!p->auth_state) { /* still running: wake it from any wait or blocked read / write */
		(void)freerdp_abort_connect_context(&p->ctx);
		shutdown(p->fd, SHUT_RDWR);
	}
	(void)WaitForSingleObject(p->auth_thread, INFINITE);
	(void)CloseHandle(p->auth_thread);
	p->auth_thread = NULL;
}

void nx_peers_auth_tick(struct nx_server *srv)
{
	for (int i = 0; i < srv->npeers; i++) {
		struct nx_peer *p = P(srv->peers[i]->context);
		if (p->auth_thread && __atomic_load_n(&p->auth_state, __ATOMIC_ACQUIRE)) {
			auth_join(p);
			if (p->auth_state == 1)
				continue;
			nx_peer_close(srv->peers[i--]);
			continue;
		}
		/* LoginGraceTime: whoever does not sign in in time gives the place free */
		if (in_auth(p) && nx_now_us() - p->connected_us > (uint64_t)srv->cfg.preauth_sec * 1000000) {
			NX_LOG("%s did not sign in within %d s: dropping", srv->peers[i]->hostname, srv->cfg.preauth_sec);
			p->auth_timeout = true;
			nx_peer_close(srv->peers[i--]);
		}
	}
}

BOOL nx_peer_accepted(freerdp_listener *l, freerdp_peer *client)
{
	struct nx_server *srv = l->info;
	if (!srv->cfg.allow_wan && !is_lan(client->hostname)) {
		NX_LOG("rejecting non-LAN client %s (use --allow-wan)", client->hostname);
		freerdp_peer_free(client);
		return TRUE;
	}
	const char *why = admission(srv, client->hostname);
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
	if (srv->npeers >= NX_MAX_CONN) {
		NX_LOG("rejecting %s: %d clients already connected", client->hostname, srv->npeers);
		freerdp_peer_free(client);
		return TRUE;
	}
	client->ContextSize = sizeof(struct nx_peer);
	client->ContextNew = ctx_new;
	client->ContextFree = ctx_free;
	client->ContextExtra = srv;
	int fd = client->sockfd; /* FreeRDP takes it over (keepalive and a 9 s TCP_USER_TIMEOUT included) and sets it to -1 */
	if (!freerdp_peer_context_new(client))
		return FALSE; /* the listener frees the peer */
	P(client->context)->fd = fd;
	if (!setup_settings(srv, client->context->settings))
		goto fail;
	if (client->context->autodetect)
		client->context->autodetect->RTTMeasureResponse = on_rtt_response;
	{ /* detect dead peers (and keep NAT state) even when idle */
		int on = 1, idle = 15, intvl = 5, cnt = 4;
		(void)setsockopt(fd, SOL_SOCKET, SO_KEEPALIVE, &on, sizeof(on));
		(void)setsockopt(fd, IPPROTO_TCP, TCP_KEEPIDLE, &idle, sizeof(idle));
		(void)setsockopt(fd, IPPROTO_TCP, TCP_KEEPINTVL, &intvl, sizeof(intvl));
		(void)setsockopt(fd, IPPROTO_TCP, TCP_KEEPCNT, &cnt, sizeof(cnt));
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
	unsigned ai = srv->accept_i++ % NX_ACCEPT_ALL;
	snprintf(srv->accepts[ai].ip, sizeof(srv->accepts[ai].ip), "%s", client->hostname);
	srv->accepts[ai].t = nx_now_us();
	srv->rejected = 0;
	P(client->context)->auth_thread = CreateThread(NULL, 0, auth_thread, client, 0, NULL);
	if (!P(client->context)->auth_thread)
		goto fail;
	srv->peers[srv->npeers++] = client;
	return TRUE;
fail:
	freerdp_peer_context_free(client);
	return FALSE; /* the listener frees the peer: freeing it here too was a double free */
}

DWORD nx_peer_handles(freerdp_peer *client, HANDLE *h, DWORD max)
{
	struct nx_peer *p = P(client->context);
	DWORD n = client->GetEventHandles(client, h, max);
	if (n == 0 || n + 6 > max)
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
	nx_disp_check(p);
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
	auth_join(p);
	NX_LOG("client %s disconnected", client->hostname);
	/* a connection that never authenticated counts as a failed attempt (NLA failures end inside FreeRDP before
	 * PostConnect), however fast it was: on a local network a wrong password takes a few milliseconds */
	/* mstsc often drops its first connection right after a successful CredSSP exchange:
	 * a plain transport reset is not a password failure */
	UINT32 err = freerdp_get_last_error(client->context);
	if (!p->authenticated && p->auth_state == 2 && !p->auth_timeout && err != FREERDP_ERROR_CONNECT_TRANSPORT_FAILED)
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
