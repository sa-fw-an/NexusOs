/* nexus-rdp: the gate before creating virtual screens, and the picture shown while it is closed.
 *
 * Creating a headless output on a busy computer can stall the graphics driver, so it waits:
 *  - after boot (settle_sec) and after the last output change (output_cooldown_sec): fixed times that end by themselves;
 *  - while the computer is busy. The load average alone says little (1.5 is nothing for 8 threads), so what counts is
 *    whether work is stuck: load above the number of cores, memory or disk pressure (/proc/pressure), and how long the
 *    compositor needs to answer. "Busy" ends the waiting after busy_max_sec as long as the compositor still answers:
 *    the owner's own long build must not lock the owner out.
 * The client has signed in already and sees a message instead of a closed connection. */
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <freerdp/codec/color.h>
#include <freerdp/codec/progressive.h>
#include <libavfilter/avfilter.h>
#include <libavfilter/buffersink.h>
#include <libavutil/frame.h>
#include "gate.h"
#include "wl.h"

#define MEM_FULL_MAX 10.0
#define IO_FULL_MAX 40.0
#define REPLY_SLOW_US 100000  /* a compositor that needs this long for an empty request is starved */
#define REPLY_STUCK_US 400000 /* no exception from waiting */

static double read_double(const char *path, const char *key)
{
	FILE *f = fopen(path, "r");
	char line[256];
	double v = 0;
	if (!f)
		return 0;
	while (fgets(line, sizeof(line), f)) {
		if (key) {
			char *a = strncmp(line, key, strlen(key)) ? NULL : strstr(line, "avg10=");
			if (a && sscanf(a + 6, "%lf", &v) == 1)
				break;
		} else if (sscanf(line, "%lf", &v) == 1)
			break;
	}
	fclose(f);
	return v;
}

/* worst of three empty round trips to the compositor */
static uint64_t compositor_reply_us(struct nx_wl *wl)
{
	uint64_t worst = 0;
	for (int i = 0; i < 3; i++) {
		uint64_t t = nx_now_us();
		if (wl_display_roundtrip(wl->dpy) < 0)
			return UINT64_MAX;
		t = nx_now_us() - t;
		if (t > worst)
			worst = t;
	}
	return worst;
}

const char *nx_gate(struct nx_server *srv, uint64_t waited_us, int *secs)
{
	uint64_t now = nx_now_us();
	*secs = 0;
	if (srv->session && srv->session->nmons)
		return NULL; /* the screens exist (in use, or kept for a reconnect) */
	double up = read_double("/proc/uptime", NULL);
	if (up > 0 && up < srv->cfg.settle_sec) {
		*secs = (int)(srv->cfg.settle_sec - up) + 1;
		return "The computer has just started";
	}
	uint64_t cool = (uint64_t)srv->cfg.output_cooldown_sec * 1000000, since = now - srv->last_output_op_us;
	if (srv->last_output_op_us && since < cool) {
		*secs = (int)((cool - since) / 1000000) + 1;
		return "The screens were changed a moment ago";
	}
	double load = read_double("/proc/loadavg", NULL);
	bool busy = load > srv->cfg.settle_load || read_double("/proc/pressure/memory", "full") > MEM_FULL_MAX ||
	            read_double("/proc/pressure/io", "full") > IO_FULL_MAX;
	uint64_t reply = compositor_reply_us(srv->wl);
	if (!busy && reply < REPLY_SLOW_US)
		return NULL;
	if (waited_us >= (uint64_t)srv->cfg.busy_max_sec * 1000000 && reply < REPLY_STUCK_US) {
		NX_LOG("still busy after %d s (load %.1f, compositor answers in %.1f ms): creating the screens now",
		       srv->cfg.busy_max_sec, load, (double)reply / 1000.0);
		return NULL;
	}
	if (waited_us < (uint64_t)srv->cfg.busy_max_sec * 1000000)
		*secs = (int)(srv->cfg.busy_max_sec - waited_us / 1000000);
	return "The computer is busy";
}

/* ---------------- the picture ---------------- */

/* text on a plain background; libavfilter is linked anyway and draws with the system's sans font */
static AVFrame *draw(int w, int h, const char *text, const char *sub)
{
	char d[768];
	int fs = h / 30 < w / 48 ? h / 30 : w / 48; /* upright screens are narrow */
	if (fs < 12)
		fs = 12;
	AVFilterGraph *g = avfilter_graph_alloc();
	AVFilterContext *sink = NULL;
	AVFilterInOut *in = NULL, *out = NULL;
	AVFrame *f = NULL;
	snprintf(d, sizeof(d),
	         "color=c=0x16181d:s=%dx%d:r=1,format=bgr0,drawtext=font=sans:text='%s':fontcolor=0xe6e8ec:fontsize=%d:x=(w-text_w)/2:y=h/2-%d,"
	         "drawtext=font=sans:text='%s':fontcolor=0x9aa0aa:fontsize=%d:x=(w-text_w)/2:y=h/2+%d",
	         w, h, text, fs, fs * 3 / 2, sub, fs * 2 / 3, fs / 4);
	if (g && avfilter_graph_parse2(g, d, &in, &out) >= 0 && out && !in &&
	    avfilter_graph_create_filter(&sink, avfilter_get_by_name("buffersink"), "out", NULL, NULL, g) >= 0 &&
	    avfilter_link(out->filter_ctx, (unsigned)out->pad_idx, sink, 0) >= 0 && avfilter_graph_config(g, NULL) >= 0 &&
	    (f = av_frame_alloc()) && av_buffersink_get_frame(sink, f) < 0)
		av_frame_free(&f);
	avfilter_inout_free(&in);
	avfilter_inout_free(&out);
	avfilter_graph_free(&g);
	return f;
}

void nx_waitpic_show(struct nx_peer *p, const char *text, int secs)
{
	int w = p->want.m[0].w, h = p->want.m[0].h;
	if (!p->gfx_ready || p->sess)
		return;
	if (!p->surface_ids[0] && !nx_gfx_wait_surface(p, w, h))
		return;
	char t[128], sub[128];
	snprintf(t, sizeof(t), "%s. Your screens are being prepared.", text);
	if (secs > 0)
		snprintf(sub, sizeof(sub), "At most %d seconds. There is no need to connect again.", (secs + 4) / 5 * 5);
	else
		snprintf(sub, sizeof(sub), "This takes a moment. There is no need to connect again.");
	AVFrame *f = draw(w, h, t, sub);
	if (!f || f->format != AV_PIX_FMT_BGR0 || f->width != w || f->height != h) {
		NX_ERR("cannot draw the waiting picture");
		av_frame_free(&f);
		return;
	}
	PROGRESSIVE_CONTEXT *pc = progressive_context_new(TRUE);
	REGION16 reg;
	RECTANGLE_16 all = { 0, 0, (UINT16)w, (UINT16)h };
	BYTE *data = NULL;
	UINT32 len = 0;
	region16_init(&reg);
	(void)region16_union_rect(&reg, &reg, &all);
	struct nx_rect box = { 0, 0, w, h };
	if (pc && progressive_compress(pc, f->data[0], (UINT32)(f->linesize[0] * h), PIXEL_FORMAT_BGRX32, (UINT32)w, (UINT32)h,
	                               (UINT32)f->linesize[0], &reg, &data, &len) > 0)
		nx_gfx_send_progressive(p, 0, data, len, &box);
	region16_uninit(&reg);
	progressive_context_free(pc);
	av_frame_free(&f);
}
