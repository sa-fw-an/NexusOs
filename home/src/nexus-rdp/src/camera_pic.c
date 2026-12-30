/* nexus-rdp: decode and scale the pictures of the client's camera (see camera_pic.h) */
#include <stdlib.h>
#include <string.h>
#include <libavcodec/avcodec.h>
#include <libavutil/opt.h>
#include <libswscale/swscale.h>
#include "camera_pic.h"

struct nx_cam_dec {
	CAM_MEDIA_TYPE_DESCRIPTION t;
	AVCodecContext *c; /* NULL: raw */
	AVPacket *pkt;
	AVFrame *in, *last;
	struct SwsContext *sws;
	int w, h, fmt, range, matrix; /* what sws was made for */
	int dx, dy, dw, dh;
};

struct nx_cam_dec *nx_cam_dec_new(const CAM_MEDIA_TYPE_DESCRIPTION *t)
{
	struct nx_cam_dec *d = calloc(1, sizeof(*d));
	if (!d)
		return NULL;
	d->t = *t;
	if (nx_cam_raw_size(t))
		return d;
	const AVCodec *codec = avcodec_find_decoder(t->Format == CAM_MEDIA_FORMAT_H264 ? AV_CODEC_ID_H264 : AV_CODEC_ID_MJPEG);
	d->c = codec ? avcodec_alloc_context3(codec) : NULL;
	d->pkt = av_packet_alloc();
	d->in = av_frame_alloc();
	d->last = av_frame_alloc();
	if (!d->c || !d->pkt || !d->in || !d->last)
		goto fail;
	d->c->thread_count = 1; /* frame threads would add a delay of several pictures */
	d->c->flags |= AV_CODEC_FLAG_LOW_DELAY;
	d->c->max_pixels = (int64_t)NX_CAM_MAX_W * NX_CAM_MAX_H; /* the stream may claim another size than the list did */
	av_opt_set_int(d->c, "log_level_offset", 64, 0);        /* broken data must not fill the journal */
	if (avcodec_open2(d->c, codec, NULL) < 0)
		goto fail;
	return d;
fail:
	nx_cam_dec_free(d);
	return NULL;
}

void nx_cam_dec_free(struct nx_cam_dec *d)
{
	if (!d)
		return;
	avcodec_free_context(&d->c);
	av_packet_free(&d->pkt);
	av_frame_free(&d->in);
	av_frame_free(&d->last);
	sws_freeContext(d->sws);
	free(d);
}

static void fill(uint8_t *out, uint8_t y)
{
	for (size_t i = 0; i < NX_CAM_BYTES; i += 2) {
		out[i] = y;
		out[i + 1] = 128;
	}
}

/* the whole picture, centred, sides black where the shape differs */
static int put(struct nx_cam_dec *d, const uint8_t *const *data, const int *stride, int w, int h, int fmt, int range,
               int matrix, uint8_t *out)
{
	if (w < 16 || h < 16 || w > NX_CAM_MAX_W || h > NX_CAM_MAX_H)
		return -1;
	if (!d->sws || d->w != w || d->h != h || d->fmt != fmt || d->range != range || d->matrix != matrix) {
		if ((int64_t)w * NX_CAM_H >= (int64_t)h * NX_CAM_W) {
			d->dw = NX_CAM_W;
			d->dh = (int)((int64_t)h * NX_CAM_W / w);
		} else {
			d->dh = NX_CAM_H;
			d->dw = (int)((int64_t)w * NX_CAM_H / h);
		}
		d->dw = d->dw < 16 ? 16 : d->dw & ~1;
		d->dh = d->dh < 16 ? 16 : d->dh & ~1;
		d->dx = (NX_CAM_W - d->dw) / 2 & ~1;
		d->dy = (NX_CAM_H - d->dh) / 2;
		sws_freeContext(d->sws);
		d->sws = sws_getContext(w, h, fmt, d->dw, d->dh, AV_PIX_FMT_YUYV422, SWS_BILINEAR, NULL, NULL, NULL);
		if (!d->sws)
			return -1;
		/* readers of a V4L2 device take YUY2 as BT.601, limited range */
		(void)sws_setColorspaceDetails(d->sws, sws_getCoefficients(matrix), range, sws_getCoefficients(SWS_CS_ITU601), 0,
		                               0, 1 << 16, 1 << 16);
		d->w = w;
		d->h = h;
		d->fmt = fmt;
		d->range = range;
		d->matrix = matrix;
		fill(out, 16);
	}
	uint8_t *dst[4] = { out + d->dy * NX_CAM_STRIDE + d->dx * 2 };
	int ds[4] = { NX_CAM_STRIDE };
	return sws_scale(d->sws, data, stride, 0, h, dst, ds) == d->dh ? 1 : -1;
}

static int feed_raw(struct nx_cam_dec *d, const uint8_t *p, size_t len, uint8_t *out)
{
	int w = (int)d->t.Width, h = (int)d->t.Height, fmt = AV_PIX_FMT_NONE;
	const uint8_t *data[4] = { p };
	int st[4] = { w };
	if (len != nx_cam_raw_size(&d->t))
		return -1;
	switch (d->t.Format) {
	case CAM_MEDIA_FORMAT_YUY2: fmt = AV_PIX_FMT_YUYV422; st[0] = w * 2; break;
	case CAM_MEDIA_FORMAT_NV12: fmt = AV_PIX_FMT_NV12; data[1] = p + w * h; st[1] = w; break;
	case CAM_MEDIA_FORMAT_I420:
		fmt = AV_PIX_FMT_YUV420P;
		data[1] = p + w * h;
		data[2] = data[1] + w * h / 4;
		st[1] = st[2] = w / 2;
		break;
	case CAM_MEDIA_FORMAT_RGB24: fmt = AV_PIX_FMT_BGR24; st[0] = w * 3; break; /* Windows order */
	case CAM_MEDIA_FORMAT_RGB32: fmt = AV_PIX_FMT_BGR0; st[0] = w * 4; break;
	default: return -1;
	}
	if ((d->t.Flags & CAM_MEDIA_TYPE_DESCRIPTION_FLAG_BottomUpImage) && !data[1]) {
		data[0] += (size_t)st[0] * (size_t)(h - 1);
		st[0] = -st[0];
	}
	return put(d, data, st, w, h, fmt, fmt == AV_PIX_FMT_BGR24 || fmt == AV_PIX_FMT_BGR0, SWS_CS_ITU601, out);
}

int nx_cam_dec_feed(struct nx_cam_dec *d, const uint8_t *data, size_t len, uint8_t *out)
{
	if (!nx_cam_sample_ok(&d->t, len))
		return -1;
	if (!d->c)
		return feed_raw(d, data, len, out);
	if (av_new_packet(d->pkt, (int)len) < 0)
		return -1;
	memcpy(d->pkt->data, data, len);
	int rc = avcodec_send_packet(d->c, d->pkt), got = 0;
	av_packet_unref(d->pkt);
	if (rc < 0 && rc != AVERROR(EAGAIN))
		return -1;
	/* every sample is decoded (H.264 needs them all), only the newest picture is converted */
	while (avcodec_receive_frame(d->c, d->in) >= 0) {
		av_frame_unref(d->last);
		av_frame_move_ref(d->last, d->in);
		got = 1;
	}
	if (!got)
		return 0;
	int fmt = d->last->format, range = d->last->color_range == AVCOL_RANGE_JPEG;
	switch (fmt) { /* the old full range names of the same layouts */
	case AV_PIX_FMT_YUVJ420P: fmt = AV_PIX_FMT_YUV420P; range = 1; break;
	case AV_PIX_FMT_YUVJ422P: fmt = AV_PIX_FMT_YUV422P; range = 1; break;
	case AV_PIX_FMT_YUVJ444P: fmt = AV_PIX_FMT_YUV444P; range = 1; break;
	default: break;
	}
	int matrix = d->last->colorspace == AVCOL_SPC_BT709 ? SWS_CS_ITU709 : SWS_CS_ITU601;
	rc = put(d, (const uint8_t *const *)d->last->data, d->last->linesize, d->last->width, d->last->height, fmt, range, matrix, out);
	av_frame_unref(d->last);
	return rc;
}

void nx_cam_draw_off(uint8_t *out)
{
	fill(out, 30);
	const int cx = NX_CAM_W / 2, cy = NX_CAM_H / 2;
	for (int y = -80; y <= 80; y++)
		for (int x = -110; x <= 110; x++) {
			bool body = x >= -90 && x <= 40 && y >= -45 && y <= 45;
			bool hood = x > 50 && x <= 90 && y >= -(x - 20) / 2 && y <= (x - 20) / 2;
			int off = x * 2 - y * 3; /* the line across, with a gap around it */
			bool line = off > -12 && off < 12 && y > -65 && y < 65, gap = off > -30 && off < 30;
			if (line || ((body || hood) && !gap))
				out[(cy + y) * NX_CAM_STRIDE + (cx + x) * 2] = 130;
		}
}
