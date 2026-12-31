/* nexus-rdp: per-client link model (RTT + bandwidth) and frame flow control.
 *
 * RTT: MS-RDPBCGR auto-detect RTT Measure Request/Response (in-band, so it measures the
 * whole path incl. a Cloudflare tunnel), with frame-ack latency as a fallback. The results go
 * back to the client in Network Characteristics Result PDUs (what mstsc's connection-quality
 * display shows), like gnome-remote-desktop does.
 * Bandwidth: delivery rate of acknowledged frames (bytes / time the pipe needed to drain
 * them), max-filtered over a few seconds.
 * Flow control: a frame may be sent while in-flight frames < max(2, min(RTT*fps + 2, fps))
 * (gnome-remote-desktop's rule) AND in-flight bytes < bandwidth * (base RTT + 30 ms), so the
 * TCP/tunnel queue never holds more than ~30 ms of video: new frames are captured only when
 * they can leave immediately, and skipped frames merge into the next one. */
#pragma once
#include <stdbool.h>
#include <stdint.h>

#define NX_LINK_HIST 64

struct nx_link {
	uint32_t bytes[NX_LINK_HIST];
	uint64_t sent_us[NX_LINK_HIST];
	uint64_t inflight_bytes;
	uint64_t prev_ack_us;
	/* RTT (us) */
	uint64_t base_rtt, avg_rtt; /* min over 10 s / EWMA */
	uint64_t base_rtt_win, base_rtt_win_t;
	bool have_ping_rtt;
	/* auto-detect pings */
	uint16_t ping_seq;
	uint64_t ping_sent[16];
	uint64_t last_ping, last_netchar;
	/* bandwidth (bit/s), windowed max of delivery-rate samples */
	double bw, bw_cur_max, bw_prev_max;
	double avg_frame; /* EWMA of frame size (bytes) */
	uint64_t bw_win_t;
	/* stats */
	uint64_t pings, pongs;
};

void nx_link_init(struct nx_link *l);
void nx_link_sent(struct nx_link *l, uint32_t frame_id, uint32_t bytes);
void nx_link_acked(struct nx_link *l, uint32_t frame_id);
void nx_link_forget(struct nx_link *l); /* nothing is in flight */
void nx_link_rtt(struct nx_link *l, uint64_t rtt_us, bool from_ping);
/* may another frame of ~next_bytes go out now? */
bool nx_link_can_send(const struct nx_link *l, uint32_t inflight_frames, int fps);
/* bytes the pipe can take right now without building a queue (for paced bulk data) */
uint64_t nx_link_budget(const struct nx_link *l);
double nx_link_mbps(const struct nx_link *l);
double nx_link_rtt_ms(const struct nx_link *l);
double nx_link_base_rtt_ms(const struct nx_link *l);
