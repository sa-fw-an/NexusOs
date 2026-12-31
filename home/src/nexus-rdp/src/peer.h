/* nexus-rdp: server + per-connection state */
#pragma once
#include <freerdp/freerdp.h>
#include <freerdp/listener.h>
#include <freerdp/peer.h>
#include <freerdp/server/disp.h>
#include <freerdp/server/rdpgfx.h>
#include "common.h"
#include "session.h"
#include "link.h"

#define NX_CODEC_PROGRESSIVE 0 /* RemoteFX progressive, CPU, exact colours (default) */
#define NX_CODEC_AVC 1         /* H.264 VAAPI + progressive refinement */

struct nx_wl;
struct nx_frame;
struct nx_clip;
struct nx_audio;
struct nx_touch;
struct nx_mic;
struct nx_cam;

struct nx_config {
	const char *bind;
	int port;
	char cert[512], key[512], sam[512];
	bool nla;           /* SAM file present */
	bool allow_tls_pam; /* accept TLS-only clients, password checked by PAM */
	int fps, qp;
	bool paint_cursor; /* cursor baked into the video instead of a native pointer */
	bool dmabuf;       /* zero-copy capture */
	bool allow_wan;
	bool focus_output; /* move focus to RDP-1 on connect */
	bool lid_mode;     /* when the internal panel is off, move its workspaces to RDP-1 */
	int grace_sec;     /* keep outputs after the last disconnect */
	bool clipboard, audio, mic, camera;
	bool refine;   /* 4:4:4 progressive refinement of still areas */
	int max_mbps;  /* 0 = constant quality (CQP) */
	int codec;     /* NX_CODEC_* in use */
	bool codec_auto; /* pick per link: AVC on slow / high-RTT links, progressive on LAN */
	uint64_t codec_switch_us, codec_want_since;
	int codec_want;
	bool avc_full_range;
	bool scroll_invert; /* runtime.conf scroll=invert */
	char runtime_conf[512]; /* SIGHUP re-reads it: codec=, cursor=, avc_range= */
	/* output-churn guards: a new desktop session (= new
	 * headless outputs) only once the machine has settled, and never right after the last
	 * output create/remove */
	int settle_sec;        /* minimum uptime before the first output is created (default 120) */
	double settle_load;    /* 1-min load average that counts as busy (default: the number of cores, see gate.c) */
	int busy_max_sec;      /* wait at most this long for a busy computer (default 45) */
	int output_cooldown_sec; /* min gap between output removal/creation (default 60) */
	int preauth_sec;       /* drop connections not authenticated after this (default 30) */
};

#define NX_ACCEPT_WINDOW_US (30ull * 1000000)
#define NX_ACCEPT_PER_IP 8 /* new connections per window from one address ... */
#define NX_ACCEPT_ALL 64   /* ... and from all together */
#define NX_UNAUTH_PER_IP 3 /* not yet signed in at the same time, per address (mstsc: probe + real) */
#define NX_UNAUTH_ALL 12   /* ... and from all together: then the oldest gives way */
#define NX_MAX_CONN 20

struct nx_server {
	struct nx_config cfg;
	struct nx_wl *wl;
	freerdp_listener *listener;
	freerdp_peer *peers[NX_MAX_CONN]; /* every connection, signed in or not */
	HANDLE wake;                      /* a sign-in thread has finished */
	int npeers;
	struct nx_session *session;
	uint64_t last_output_op_us;          /* last headless output create/remove */
	struct {
		char ip[64];
		uint64_t t;
	} accepts[NX_ACCEPT_ALL]; /* ring of recent connections (storm guard) */
	unsigned accept_i;
	unsigned rejected;                   /* storm/settle rejections (log throttling) */
};

#define NX_PTR_CACHE 32

struct nx_peer {
	rdpContext ctx; /* must be first */
	struct nx_server *srv;
	struct nx_session *sess;
	HANDLE vcm;
	RdpgfxServerContext *gfx;
	DispServerContext *disp;
	bool authenticated, activated, gfx_opened, gfx_ready, h264, suppressed, disp_opened;
	uint32_t caps_version;
	uint32_t layout_serial; /* session layout the surfaces were built for */
	uint16_t surface_ids[NX_MAX_MONS];
	uint16_t next_surface;
	uint32_t frame_id, last_ack;
	bool ack_suspended;
	bool need_idr[NX_MAX_MONS];
	uint64_t sent_us[64];
	struct nx_link link;
	uint64_t last_heartbeat;            /* RTT / bandwidth / flow control */
	uint8_t *stale[NX_MAX_MONS];    /* progressive: 64x64 tiles changed since this peer's last frame */
	int stale_n[NX_MAX_MONS];
	unsigned acks;
	uint64_t ack_us;
	uint64_t connected_us;
	/* Sign-in (TLS + NLA) runs in its own thread, because FreeRDP waits there for the other side without a time
	 * limit. The main loop does not touch the connection until the thread has ended. */
	HANDLE auth_thread;
	int auth_state; /* 0 running, 1 signed in, 2 failed */
	bool auth_timeout;        /* dropped because it took too long: not a wrong password */
	bool logon;               /* set by the Logon callback: the exchange is complete */
	int fd;                   /* the socket, owned by FreeRDP: only for shutdown() and SIOCOUTQ */
	/* signed in, but the screens cannot be created yet (gate.c) */
	bool waiting;
	uint64_t wait_since, wait_check, wait_shown;
	const char *wait_text;
	struct nx_layout want;
	struct nx_layout disp_new; /* a new size from the client, not yet looked at (disp.c) */
	bool disp_due;
	uint32_t kbd;
	/* native pointer */
	uint32_t cursor_serial;
	bool cursor_hidden;
	uint32_t ptr_hash[NX_PTR_CACHE];
	uint32_t ptr_next;
	uint32_t ptr_cache_size;
	bool large_ptr;
	/* channels */
	struct nx_clip *clip;
	bool clip_tried, audio_tried, mic_tried, cam_tried, touch_tried;
	struct nx_audio *audio;
	struct nx_mic *mic;
	struct nx_cam *cam;
	struct nx_touch *touch;
};

BOOL nx_peer_accepted(freerdp_listener *l, freerdp_peer *client);
DWORD nx_peer_handles(freerdp_peer *client, HANDLE *h, DWORD max);
BOOL nx_peer_check(freerdp_peer *client); /* FALSE when the connection is gone */
void nx_peer_close(freerdp_peer *client);
/* main loop: take over connections whose sign-in has ended, drop those that take too long */
void nx_peers_auth_tick(struct nx_server *srv);
/* main loop: start the sessions of clients that wait for their screens */
void nx_peers_wait_tick(struct nx_server *srv);
/* bytes accepted by the kernel but not yet acknowledged by the client */
size_t nx_peer_unsent(const struct nx_peer *p);

/* called by the session */
bool nx_peer_can_send(struct nx_peer *p);
void nx_peer_send_frame(struct nx_peer *p, int mon, uint8_t *data, size_t len, bool idr,
                        const struct nx_rect *rects, int nrects);
void nx_peer_send_cursor(struct nx_peer *p);
void nx_peer_net_tick(struct nx_peer *p); /* auto-detect pings + network characteristics */

/* gfx.c */
BOOL nx_gfx_open(struct nx_peer *p);
void nx_gfx_close(struct nx_peer *p);
BOOL nx_gfx_reset(struct nx_peer *p); /* ResetGraphics + surfaces for the session layout */
/* the same for a client without a session: one surface on its first monitor, for the waiting picture */
BOOL nx_gfx_wait_surface(struct nx_peer *p, int w, int h);
BOOL nx_gfx_send_avc420(struct nx_peer *p, int mon, uint8_t *data, size_t len,
                        const struct nx_rect *rects, int nrects);
uint32_t nx_gfx_inflight(struct nx_peer *p);
BOOL nx_gfx_send_planar(struct nx_peer *p, int mon, int n, const struct nx_rect *rects,
                        uint8_t *const *datas, const uint32_t *lens);
/* one progressive (RemoteFX) surface command covering box */
BOOL nx_gfx_send_progressive(struct nx_peer *p, int mon, uint8_t *data, uint32_t len,
                             const struct nx_rect *box);

/* disp.c */
BOOL nx_disp_open(struct nx_peer *p);
void nx_disp_check(struct nx_peer *p); /* main loop: a new size from the client */
void nx_disp_close(struct nx_peer *p);

/* pointer.c */
void nx_pointer_send(struct nx_peer *p, const struct nx_cursor_state *c);
