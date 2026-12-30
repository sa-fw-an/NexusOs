/* camera redirection: what is accepted from a client, which format is asked for, the order of the requests, the picture.
 * Synthetic pictures only. */
#include <assert.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <libavcodec/avcodec.h>
#include <libavutil/opt.h>
#include "camera_pic.h"
#include "camera_proto.h"
#undef NDEBUG
#define T(f, w, h, n) { CAM_MEDIA_FORMAT_##f, w, h, n, 1, 1, 1, 0 }
#define PICK(...) ({ CAM_MEDIA_TYPE_DESCRIPTION l[] = { __VA_ARGS__ }; nx_cam_pick(l, sizeof(l) / sizeof(l[0])); })
#define S 1000000ull
#define CHECK(x) do { if (!(x)) { fprintf(stderr, "%s:%d: %s\n", __FILE__, __LINE__, #x); exit(1); } } while (0)

static void choice(void)
{
	CHECK(PICK(T(YUY2, 640, 480, 15), T(MJPG, 1280, 720, 30), T(H264, 1280, 720, 30), T(H264, 1920, 1080, 30)) == 2);
	CHECK(PICK(T(MJPG, 640, 480, 30), T(MJPG, 1920, 1080, 30), T(MJPG, 1280, 720, 30)) == 2);
	CHECK(PICK(T(H264, 640, 480, 30), T(MJPG, 1280, 720, 30)) == 1);
	CHECK(PICK(T(H264, 1280, 720, 60), T(H264, 1280, 720, 30)) == 1);
	CHECK(PICK(T(H264, 1280, 720, 10), T(MJPG, 1280, 720, 30)) == 1);
	CHECK(PICK(T(H264, 1920, 1080, 30)) == 0);
	CHECK(PICK(T(H264, 320, 240, 30), T(H264, 1920, 1080, 30)) == 1);
	CHECK(PICK(T(YUY2, 640, 480, 15), T(YUY2, 640, 480, 30), T(YUY2, 1280, 720, 10)) == 0); /* raw: small only */
	CHECK(PICK(T(YUY2, 1280, 720, 30)) == -1);
	CHECK(nx_cam_pick(NULL, 0) == -1);
	/* nonsense */
	CHECK(PICK(T(INVALID, 1280, 720, 30)) == -1);
	CHECK(PICK({ 99, 1280, 720, 30, 1, 1, 1, 0 }) == -1);
	CHECK(PICK(T(H264, 0, 720, 30), T(H264, 1281, 720, 30), T(H264, 65536, 65536, 30), T(H264, UINT32_MAX, 2, 30)) == -1);
	CHECK(PICK(T(H264, 1280, 720, 0), T(H264, 1280, 720, 1000), { CAM_MEDIA_FORMAT_H264, 1280, 720, 30, 0, 1, 1, 0 }) == -1);
	CAM_MEDIA_TYPE_DESCRIPTION y = T(YUY2, 640, 480, 15), h = T(H264, 1280, 720, 30);
	CHECK(nx_cam_sample_ok(&y, 640 * 480 * 2) && !nx_cam_sample_ok(&y, 640 * 480 * 2 - 1) && !nx_cam_sample_ok(&y, 0));
	CHECK(nx_cam_sample_ok(&h, 1) && !nx_cam_sample_ok(&h, 0) && !nx_cam_sample_ok(&h, NX_CAM_MAX_SAMPLE + 1));
	CHECK(nx_cam_name_ok("RDCamera_Device_0") && nx_cam_name_ok("cam-1"));
	CHECK(!nx_cam_name_ok("") && !nx_cam_name_ok(NULL) && !nx_cam_name_ok("a b") && !nx_cam_name_ok("a\n"));
	CHECK(!nx_cam_name_ok("RDCamera_Device_Enumerator") && !nx_cam_name_ok("microsoft::Windows::RDS::Graphics") && !nx_cam_name_ok("CLIPRDR"));
	char lng[400];
	memset(lng, 'a', sizeof(lng));
	lng[299] = 0;
	CHECK(!nx_cam_name_ok(lng));
}

/* ---------- a client's camera that writes down what it is asked ---------- */
static char L[4096];
static int samples;
static bool fail_send;
static bool note(char c) { size_t n = strlen(L); L[n] = c; L[n + 1] = 0; return !fail_send; }
static bool a(void *u) { return note('A'); }
static bool d(void *u) { return note('D'); }
static bool s(void *u) { return note('S'); }
static bool t(void *u, uint8_t i) { return note((char)('0' + i)); }
static bool g(void *u, uint8_t i, const CAM_MEDIA_TYPE_DESCRIPTION *x) { return note('G'); }
static bool h(void *u) { return note('H'); }
static bool q(void *u, uint8_t i) { samples++; return true; }
static const struct nx_cam_ops ops = { a, d, s, t, g, h, q };
static struct nx_cam_sm m;
static bool said(const char *x) { bool ok = !strcmp(L, x); if (!ok) fprintf(stderr, "asked %s, expected %s\n", L, x); L[0] = 0; return ok; }
static const CAM_STREAM_DESCRIPTION IR = { CAM_STREAM_FRAME_SOURCE_TYPE_Infrared, 1, 1, 0 }, COL = { CAM_STREAM_FRAME_SOURCE_TYPE_Color, 1, 1, 0 };
static const CAM_MEDIA_TYPE_DESCRIPTION OK_TYPE = T(H264, 1280, 720, 30), BAD_TYPE = T(H264, 9999, 720, 30);
static void fresh(void) { nx_cam_sm_init(&m, &ops, NULL); L[0] = 0; samples = 0; fail_send = false; }
static void running(uint64_t now)
{
	fresh();
	nx_cam_sm_want(&m, true, now);
	nx_cam_sm_success(&m, now);
	nx_cam_sm_streams(&m, (CAM_STREAM_DESCRIPTION[]){ IR, COL }, 2, now);
	nx_cam_sm_types(&m, &OK_TYPE, 1, now);
	nx_cam_sm_success(&m, now);
	CHECK(said("AS1G") && m.state == NX_CAM_ON && samples == NX_CAM_INFLIGHT); /* not the infrared stream */
}

static void order(void)
{
	/* nobody reads: nothing is asked, no timer runs */
	fresh();
	for (uint64_t n = 0; n < 100 * S; n += S)
		nx_cam_sm_tick(&m, n);
	CHECK(said("") && nx_cam_sm_next(&m) == UINT64_MAX);
	/* use, stop at once although samples are under way, use again without the lists */
	running(S);
	CHECK(nx_cam_sm_sample(&m, 1, 100, S));
	nx_cam_sm_want(&m, false, S);
	CHECK(said("H") && !nx_cam_sm_sample(&m, 1, 100, S));
	nx_cam_sm_success(&m, S);
	nx_cam_sm_success(&m, S);
	CHECK(said("D") && m.state == NX_CAM_OFF && nx_cam_sm_next(&m) == UINT64_MAX);
	nx_cam_sm_want(&m, true, 2 * S);
	nx_cam_sm_success(&m, 2 * S);
	nx_cam_sm_success(&m, 2 * S);
	CHECK(said("AG") && m.state == NX_CAM_ON);
	/* gone and back while the stop is under way */
	nx_cam_sm_want(&m, false, 2 * S);
	nx_cam_sm_want(&m, true, 2 * S);
	nx_cam_sm_success(&m, 2 * S);
	CHECK(said("HG"));
	/* unwanted while it starts: stopped with the answer; no answer: the channel goes */
	nx_cam_sm_want(&m, false, 2 * S);
	nx_cam_sm_success(&m, 2 * S);
	CHECK(said("H"));
	nx_cam_sm_tick(&m, 6 * S);
	CHECK(m.state == NX_CAM_DEAD);
	for (int stage = 0; stage < 4; stage++) { /* unwanted at every point before the start: it never starts */
		fresh();
		nx_cam_sm_want(&m, true, S);
		if (stage > 0) nx_cam_sm_success(&m, S);
		if (stage > 1) nx_cam_sm_streams(&m, &COL, 1, S);
		nx_cam_sm_want(&m, false, S);
		if (stage == 0) nx_cam_sm_success(&m, S);
		else if (stage == 1) nx_cam_sm_streams(&m, &COL, 1, S);
		else if (stage == 2) nx_cam_sm_types(&m, &OK_TYPE, 1, S);
		else { nx_cam_sm_tick(&m, 5 * S); CHECK(m.state == NX_CAM_DEAD); }
		CHECK(!strchr(L, 'G') && (stage == 3 || strchr(L, 'D')));
	}
	/* every silence ends */
	for (int stage = 0; stage < 4; stage++) {
		fresh();
		nx_cam_sm_want(&m, true, S);
		if (stage > 0) nx_cam_sm_success(&m, S);
		if (stage > 1) nx_cam_sm_streams(&m, &COL, 1, S);
		if (stage > 2) nx_cam_sm_types(&m, &OK_TYPE, 1, S);
		CHECK(nx_cam_sm_next(&m) <= 20 * S);
		nx_cam_sm_tick(&m, 20 * S);
		CHECK(m.state == NX_CAM_DEAD);
	}
	/* no pictures: stop, pause, again */
	running(S);
	nx_cam_sm_tick(&m, 12 * S);
	nx_cam_sm_success(&m, 12 * S);
	nx_cam_sm_success(&m, 12 * S);
	CHECK(said("HD") && nx_cam_sm_next(&m) == 17 * S);
	nx_cam_sm_tick(&m, 17 * S);
	CHECK(said("A"));
	nx_cam_sm_error(&m, 17 * S); /* camera in use elsewhere */
	nx_cam_sm_tick(&m, 18 * S);
	CHECK(said("") && m.state == NX_CAM_OFF);
	/* nothing usable: given up, not asked again */
	fresh();
	nx_cam_sm_want(&m, true, S);
	nx_cam_sm_success(&m, S);
	nx_cam_sm_streams(&m, (CAM_STREAM_DESCRIPTION[]){ COL, COL }, 2, S);
	nx_cam_sm_types(&m, &BAD_TYPE, 1, S);
	nx_cam_sm_types(&m, NULL, 0, S);
	CHECK(said("AS01D") && m.unusable);
	nx_cam_sm_success(&m, S);
	nx_cam_sm_tick(&m, 90 * S);
	CHECK(said(""));
	/* messages nobody asked for are ignored, a flood is not */
	running(S);
	for (int i = 0; i < 10; i++) nx_cam_sm_sample(&m, 1, 10, S);
	CHECK(m.inflight == 0 && !nx_cam_sm_sample(&m, 1, 10, S) && !nx_cam_sm_sample(&m, 7, 10, S));
	nx_cam_sm_streams(&m, &COL, 1, S);
	CHECK(m.state == NX_CAM_ON);
	for (int i = 0; i < 40; i++) nx_cam_sm_success(&m, S);
	CHECK(m.state == NX_CAM_DEAD);
	/* a client that answers without delay cannot make us decode more than the camera's rate (and a quarter) */
	running(S);
	int n = 0;
	for (uint64_t k = S; k < 11 * S; k += 1000) {
		for (; m.inflight > 0; n++) CHECK(nx_cam_sm_sample(&m, 1, 10, k));
		nx_cam_sm_tick(&m, k);
	}
	CHECK(n >= 300 && n <= 390);
	/* a flood of samples */
	running(S);
	for (int i = 0; i < 90; i++) nx_cam_sm_sample(&m, 1, 10, S);
	CHECK(m.state == NX_CAM_ON);
	for (int i = 0; i < 90; i++) nx_cam_sm_sample(&m, 1, 10, S);
	CHECK(m.state == NX_CAM_DEAD && m.unusable);
	/* sample errors: slower, then a new start */
	running(S);
	uint64_t k = S;
	for (int i = 0; i < 40 && m.state == NX_CAM_ON; i++) { nx_cam_sm_sample_error(&m, 1, k); k += S / 4; nx_cam_sm_tick(&m, k); }
	CHECK(said("H"));
	/* the channel does not take the request */
	fresh();
	fail_send = true;
	nx_cam_sm_want(&m, true, S);
	CHECK(m.state == NX_CAM_DEAD);
	/* random messages: no crash, and never a start or a sample request while unwanted */
	srand(1);
	for (int r = 0; r < 20000; r++) {
		if (r % 200 == 0) { fresh(); k = S; }
		k += (uint64_t)(rand() % 3) * S / 2;
		L[0] = 0;
		int before = samples;
		switch (rand() % 8) {
		case 0: nx_cam_sm_want(&m, true, k); break;
		case 1: nx_cam_sm_want(&m, false, k); break;
		case 2: nx_cam_sm_success(&m, k); break;
		case 3: nx_cam_sm_error(&m, k); break;
		case 4: nx_cam_sm_streams(&m, (CAM_STREAM_DESCRIPTION[]){ IR, COL }, (size_t)(rand() % 3), k); break;
		case 5: nx_cam_sm_types(&m, rand() % 2 ? &OK_TYPE : &BAD_TYPE, (size_t)(rand() % 2), k); break;
		case 6: nx_cam_sm_sample(&m, (uint8_t)(rand() % 3), (size_t)(rand() % 3), k); break;
		default: nx_cam_sm_tick(&m, k);
		}
		if (!m.want) CHECK(!strchr(L, 'G') && !strchr(L, 'A') && samples == before && m.state != NX_CAM_ON);
	}
}

/* ---------- pictures ---------- */
static uint8_t out[1280 * 720 * 2], off[1280 * 720 * 2];
static int Y(int x, int y) { return out[y * NX_CAM_STRIDE + x * 2]; }
static bool near(int v, int want) { return abs(v - want) <= 4; }

static void pictures(void)
{
	/* raw 4:3, left half dark, right half light: black at the sides */
	CAM_MEDIA_TYPE_DESCRIPTION ty = T(YUY2, 640, 480, 15);
	uint8_t *raw = malloc(640 * 480 * 4);
	for (int i = 0; i < 640 * 480; i++) { raw[i * 2] = i % 640 < 320 ? 60 : 200; raw[i * 2 + 1] = 128; }
	struct nx_cam_dec *x = nx_cam_dec_new(&ty);
	memset(out, 0xee, sizeof(out));
	CHECK(nx_cam_dec_feed(x, raw, 640 * 480 * 2, out) == 1 && nx_cam_dec_feed(x, raw, 640 * 480 * 2 - 2, out) == -1);
	CHECK(near(Y(20, 300), 16) && near(Y(1260, 300), 16) && near(Y(300, 300), 60) && near(Y(980, 700), 200));
	nx_cam_dec_free(x);
	/* bottom-up RGB */
	CAM_MEDIA_TYPE_DESCRIPTION tr = { CAM_MEDIA_FORMAT_RGB24, 320, 240, 15, 1, 1, 1, CAM_MEDIA_TYPE_DESCRIPTION_FLAG_BottomUpImage };
	memset(raw, 0, 320 * 240 * 3);
	memset(raw + 320 * 120 * 3, 255, 320 * 120 * 3); /* stored last = shown on top */
	x = nx_cam_dec_new(&tr);
	CHECK(nx_cam_dec_feed(x, raw, 320 * 240 * 3, out) == 1 && near(Y(640, 100), 235) && near(Y(640, 600), 16));
	nx_cam_dec_free(x);
	/* compressed: encode a grey picture, decode it; then the same data damaged */
	const enum AVCodecID id[2] = { AV_CODEC_ID_MJPEG, AV_CODEC_ID_H264 };
	for (int k = 0; k < 2; k++) {
		const AVCodec *c = avcodec_find_encoder(id[k]);
		CHECK(c);
		AVCodecContext *e = avcodec_alloc_context3(c);
		e->width = 1280; e->height = 720; e->time_base = (AVRational){ 1, 30 }; e->max_b_frames = 0;
		e->pix_fmt = k ? AV_PIX_FMT_YUV420P : AV_PIX_FMT_YUVJ420P;
		if (k) av_opt_set(e->priv_data, "tune", "zerolatency", 0);
		CHECK(avcodec_open2(e, c, NULL) >= 0);
		AVFrame *f = av_frame_alloc();
		f->format = e->pix_fmt; f->width = 1280; f->height = 720;
		CHECK(av_frame_get_buffer(f, 0) >= 0);
		AVPacket *p = av_packet_alloc();
		CAM_MEDIA_TYPE_DESCRIPTION tc = { k ? CAM_MEDIA_FORMAT_H264 : CAM_MEDIA_FORMAT_MJPG, 1280, 720, 30, 1, 1, 1, 1 };
		x = nx_cam_dec_new(&tc);
		struct nx_cam_dec *z = nx_cam_dec_new(&tc);
		int shown = 0;
		for (int i = 0; i < 40; i++) {
			CHECK(av_frame_make_writable(f) >= 0);
			for (int l = 0; l < 720; l++) memset(f->data[0] + l * f->linesize[0], 40 + i * 4, 1280);
			for (int l = 0; l < 360; l++) { memset(f->data[1] + l * f->linesize[1], 128, 640); memset(f->data[2] + l * f->linesize[2], 128, 640); }
			f->pts = i;
			CHECK(avcodec_send_frame(e, f) >= 0);
			while (avcodec_receive_packet(e, p) >= 0) {
				int rc = nx_cam_dec_feed(x, p->data, (size_t)p->size, out);
				shown += rc == 1;
				CHECK(rc == 1); /* no delay */
				int v = 40 + i * 4;
				CHECK(near(Y(640, 360), k ? v : 16 + v * 219 / 255)); /* JPEG has the full range, V4L2 the limited one */
				uint8_t *b = malloc((size_t)p->size);
				memcpy(b, p->data, (size_t)p->size);
				for (int j = 0; j < 20; j++) b[rand() % p->size] = (uint8_t)rand();
				(void)nx_cam_dec_feed(z, b, (size_t)(1 + rand() % p->size), out);
				free(b);
			}
		}
		CHECK(shown == 40);
		nx_cam_dec_free(x);
		nx_cam_dec_free(z);
		av_packet_free(&p); av_frame_free(&f); avcodec_free_context(&e);
	}
	/* pure noise */
	CAM_MEDIA_TYPE_DESCRIPTION th = OK_TYPE;
	x = nx_cam_dec_new(&th);
	for (int i = 0; i < 300; i++) { for (int j = 0; j < 5000; j++) raw[j] = (uint8_t)rand(); memcpy(raw, "\0\0\1\x67", 4); (void)nx_cam_dec_feed(x, raw, (size_t)(1 + rand() % 5000), out); }
	nx_cam_dec_free(x);
	free(raw);
	nx_cam_draw_off(off);
	CHECK(off[0] < 40 && memcmp(off, off + sizeof(off) / 2, sizeof(off) / 2));
}

int main(void)
{
	choice();
	order();
	pictures();
	puts("camera: ok");
	return 0;
}
