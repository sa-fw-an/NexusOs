/* nexus-rdp: the shared desktop session.
 * Owns the virtual monitors (Hyprland headless outputs RDP-1, RDP-2), their capture +
 * encoder, the native cursor and the input devices. Any number of peers attach to it and
 * receive the same encoded frames (multi-client = one session). The session outlives a
 * disconnect for a grace period so a reconnect finds the same outputs and windows. */
#pragma once
#include "common.h"

#define NX_MAX_MONS 2
#define NX_MAX_PEERS 4

struct nx_server;
struct nx_peer;
struct nx_output;
struct nx_capture;
struct nx_cursor;
struct nx_encoder;
struct nx_frame;
struct nx_input;

struct nx_layout_mon {
	int x, y, w, h;     /* RDP desktop coordinates (top-left of the bbox = 0,0) */
	unsigned scale_pct; /* client desktop scale factor (100 = 1.0) */
	bool primary;
};
struct nx_layout {
	int n;
	struct nx_layout_mon m[NX_MAX_MONS];
	int w, h; /* bounding box */
};

struct nx_mon_stats {
	uint64_t t0;
	unsigned frames, idr;
	uint64_t bytes, enc_us, lat_us, cap_us;
	unsigned dmg_rects;
	double dmg_pct;
};

struct nx_mon {
	struct nx_session *s;
	int idx;
	char name[16]; /* RDP-1, RDP-2 (other parts of NexusOS rely on these names) */
	struct nx_output *out;
	bool created;
	struct nx_layout_mon l;
	struct nx_capture *cap;
	struct nx_cursor *cur;
	struct nx_encoder *enc;
	bool cap_pending, need_idr, have_frame;
	unsigned enc_errors;
	bool shm_only; /* zero-copy H.264 failed here: capture to memory */
	bool missed; /* H.264: a frame was dropped, so its damage was never sent */
	const struct nx_frame *last;
	struct nx_mon_stats st;
	/* 4:4:4 refinement of areas H.264 touched, once the screen is still */
	struct nx_rect refine[16];
	int nrefine;
	bool refine_all;
	uint64_t last_motion;
	void *planar;  /* PROGRESSIVE_CONTEXT */
	void *planar2; /* BITMAP_PLANAR_CONTEXT (lossless still pass) */
	char pos[48];          /* hyprland position of the output */
	uint64_t last_fix_us;  /* last time a wrong output mode was re-applied */
	uint64_t cap_restart_us; /* last capture re-creation (compositor stopped it) */
	struct nx_capture *pcap;   /* on-demand capture WITH the cursor painted (shape identification) */
	int cand[48], ncand, cand_w, cand_h, cand_hx, cand_hy;
	uint64_t pcap_at;
	uint8_t *lossy; /* per 64x64 tile: sent lossy, not yet made exact */
	uint8_t *shadow; /* last refined pixels (diff source) */
	int shadow_w, shadow_h;
	unsigned refines;
	uint64_t refine_bytes, refine_us;
};

struct nx_cursor_state {
	uint8_t *argb;
	int w, h, hot_x, hot_y;
	uint32_t serial; /* bumps when the image changes */
	uint32_t hash;
	bool visible;
	int on_mon; /* monitor index the cursor is on, -1 none */
};

struct nx_session {
	struct nx_server *srv;
	struct nx_layout layout;
	uint32_t layout_serial;
	struct nx_mon mons[NX_MAX_MONS];
	int nmons;
	struct nx_input *in;
	struct nx_peer *peers[NX_MAX_PEERS];
	int npeers;
	struct nx_peer *owner; /* peer whose layout/keyboard is in effect */
	uint64_t remove_at;    /* grace deadline (no peers), 0 = active */
	struct nx_layout pending;
	uint64_t pending_at; /* debounce deadline for a DISP layout */
	struct nx_peer *pending_peer;
	struct nx_cursor_state cursor;
	struct nx_ctheme *ctheme;
	bool lid_takeover; /* we moved workspaces off the internal panel */
	uint64_t home_at;  /* no client: when the windows go back to the computer's own screen */
	bool home_late;     /* that screen was off when the last client left */
	bool homed;        /* they went there; a reconnect fetches them */
	struct nx_layout wish; /* wish_at != 0: a layout that could not be applied completely yet */
	uint64_t wish_at;
	bool no_avc;       /* no H.264 encoder on this computer */
	bool no_avc_peer;  /* a client cannot decode H.264 */
	bool reconfigure;  /* new captures and encoders on the next tick */
	bool applying;     /* a layout is being applied: a frame of the old size is expected */
};

/* get/create the session and attach a peer with its initial layout */
struct nx_session *nx_session_attach(struct nx_server *srv, struct nx_peer *p,
                                     const struct nx_layout *l, uint32_t kbd_lcid);
void nx_session_detach(struct nx_session *s, struct nx_peer *p);
/* DISP monitor layout from a client (debounced) */
void nx_session_request_layout(struct nx_session *s, struct nx_peer *p, const struct nx_layout *l);
/* peer's graphics pipeline is ready (or was reset): needs surfaces + IDR on every monitor */
void nx_session_peer_ready(struct nx_session *s, struct nx_peer *p);
/* peer acknowledged frames / wants a refresh */
void nx_session_kick(struct nx_session *s);
void nx_session_refresh(struct nx_session *s);
/* periodic work: debounced layout, grace removal, stats */
void nx_session_tick(struct nx_server *srv);
/* remove_outputs=false (daemon stop/restart): leave RDP-N for the next run to adopt */
void nx_session_destroy(struct nx_server *srv, bool remove_outputs);
/* record an output create/remove (cooldown); persisted in $XDG_RUNTIME_DIR so a restarted
 * daemon keeps honouring it. nx_output_op_load() reads it back at startup. */
void nx_output_op_mark(struct nx_server *srv);
uint64_t nx_output_op_load(void);
void nx_session_reconfigure(struct nx_server *srv);
/* normalize + clamp a client layout (even sizes, <= 2 monitors, origin 0,0) */
void nx_layout_normalize(struct nx_layout *l);
/* parse "WxH[@scale][+WxH...]" (monitors side by side), for tests / --layout */
/* where each monitor lies in the compositor's logical pixels. Every monitor has its own scale, so dividing its position
 * by its own scale is wrong: next to a 100 % screen of 1920 a 150 % one would start at 1280, on top of it. */
void nx_layout_logical(const struct nx_layout *l, int x[NX_MAX_MONS], int y[NX_MAX_MONS]);
bool nx_layout_parse(const char *spec, struct nx_layout *l);
