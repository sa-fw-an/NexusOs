/* nexus-rdp: link model + flow control (see link.h) */
#include <string.h>
#include "common.h"
#include "link.h"

#define BASE_RTT_WINDOW_US 30000000
#define QUEUE_SLACK_US 30000      /* tolerated queueing on top of the base RTT */
#define MIN_BUDGET (96 * 1024)
#define DEFAULT_BUDGET (512 * 1024) /* before the first bandwidth sample */

void nx_link_init(struct nx_link *l)
{
	memset(l, 0, sizeof(*l));
}

void nx_link_sent(struct nx_link *l, uint32_t frame_id, uint32_t bytes)
{
	unsigned i = frame_id % NX_LINK_HIST;
	l->bytes[i] = bytes;
	l->sent_us[i] = nx_now_us();
	l->inflight_bytes += bytes;
	l->avg_frame = l->avg_frame > 0 ? l->avg_frame * 0.875 + bytes * 0.125 : bytes;
}

void nx_link_acked(struct nx_link *l, uint32_t frame_id)
{
	unsigned i = frame_id % NX_LINK_HIST;
	uint64_t now = nx_now_us(), sent = l->sent_us[i];
	uint32_t bytes = l->bytes[i];
	if (!sent)
		return;
	l->inflight_bytes = l->inflight_bytes > bytes ? l->inflight_bytes - bytes : 0;
	l->sent_us[i] = 0;
	uint64_t lat = now - sent;
	if (!l->have_ping_rtt)
		nx_link_rtt(l, lat, false); /* upper bound (includes decode); replaced by pings */
	/* delivery rate. If the frame waited behind earlier ones (it was sent before the
	 * previous ack could have come back), the pipe was draining continuously and the
	 * inter-ack gap is its serialization time. Otherwise it is ack latency minus one base
	 * RTT of propagation. Only frames big enough to measure; EWMA, not max (ack bursts). */
	uint64_t prop = l->base_rtt;
	uint64_t busy;
	if (l->prev_ack_us && sent + prop < l->prev_ack_us)
		busy = now - l->prev_ack_us;
	else
		busy = lat > prop ? lat - prop : 0;
	l->prev_ack_us = now;
	if (bytes >= 16 * 1024) {
		if (busy < 2000)
			busy = 2000;
		double sample = bytes * 8.0 * 1e6 / (double)busy;
		l->bw = l->bw > 0 ? l->bw * 0.875 + sample * 0.125 : sample;
	}
}

void nx_link_forget(struct nx_link *l)
{
	memset(l->sent_us, 0, sizeof(l->sent_us));
	l->inflight_bytes = 0;
}

void nx_link_rtt(struct nx_link *l, uint64_t rtt, bool from_ping)
{
	uint64_t now = nx_now_us();
	if (from_ping && !l->have_ping_rtt) {
		l->have_ping_rtt = true;
		l->base_rtt = l->avg_rtt = 0;
		l->base_rtt_win = 0;
	}
	l->avg_rtt = l->avg_rtt ? (l->avg_rtt * 7 + rtt) / 8 : rtt;
	if (!l->base_rtt_win || rtt < l->base_rtt_win)
		l->base_rtt_win = rtt;
	if (!l->base_rtt || rtt < l->base_rtt)
		l->base_rtt = rtt;
	if (now - l->base_rtt_win_t > BASE_RTT_WINDOW_US) { /* let base RTT rise after a route change */
		l->base_rtt = l->base_rtt_win;
		l->base_rtt_win = 0;
		l->base_rtt_win_t = now;
	}
}

uint64_t nx_link_budget(const struct nx_link *l)
{
	if (l->bw <= 0)
		return DEFAULT_BUDGET;
	/* one RTT of data in the pipe + 30 ms of queue + one average frame, so a frame can be
	 * serializing while the previous one is still being acknowledged */
	double b = l->bw / 8.0 * (double)(l->base_rtt + QUEUE_SLACK_US) / 1e6 + l->avg_frame;
	return b < MIN_BUDGET ? MIN_BUDGET : (uint64_t)b;
}

bool nx_link_can_send(const struct nx_link *l, uint32_t inflight, int fps)
{
	uint64_t rtt = l->avg_rtt;
	uint32_t cap = (uint32_t)(rtt * (uint64_t)fps / 1000000) + 2;
	if (cap > (uint32_t)fps)
		cap = (uint32_t)fps;
	if (cap < 2)
		cap = 2;
	if (inflight >= cap)
		return false;
	return inflight == 0 || l->inflight_bytes < nx_link_budget(l);
}

double nx_link_mbps(const struct nx_link *l) { return l->bw / 1e6; }
double nx_link_rtt_ms(const struct nx_link *l) { return l->avg_rtt / 1000.0; }
double nx_link_base_rtt_ms(const struct nx_link *l) { return l->base_rtt / 1000.0; }
