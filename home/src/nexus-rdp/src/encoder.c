/* nexus-rdp: H.264 encoder.
 * Primary: VAAPI (Intel iHD) through libavcodec: BGRX upload -> scale_vaapi (GPU colour
 * conversion to NV12) -> h264_vaapi, low-power (VDEnc) if available, no B-frames,
 * long GOP with IDR on demand, async_depth=1 for minimum latency.
 * Fallback: libx264 ultrafast/zerolatency. */
#include <stdlib.h>
#include <string.h>
#include <libavcodec/avcodec.h>
#include <libavfilter/avfilter.h>
#include <libavfilter/buffersink.h>
#include <libavfilter/buffersrc.h>
#include <libavutil/hwcontext.h>
#include <libavutil/hwcontext_drm.h>
#include <libavutil/opt.h>
#include <libavutil/pixdesc.h>
#include <libswscale/swscale.h>
#include "encoder.h"

static int g_max_mbps;
static bool g_full = false;
void nx_enc_set_full_range(bool full) { g_full = full; }
void nx_enc_set_max_mbps(int mbps) { g_max_mbps = mbps; }

struct nx_encoder {
	int w, h, fps, qp;
	bool hw, dmabuf;
	AVBufferRef *drmdev, *drmframes;
	AVDRMFrameDescriptor desc;
	const char *name;
	AVBufferRef *hwdev;
	AVFilterGraph *graph;
	AVFilterContext *src, *sink;
	AVCodecContext *cc;
	AVFrame *in, *filt;
	AVPacket *pkt;
	struct SwsContext *sws;
	int64_t pts;
	uint8_t *out;
	size_t out_cap;
};

static void enc_reset(struct nx_encoder *e)
{
	avcodec_free_context(&e->cc);
	avfilter_graph_free(&e->graph);
	av_buffer_unref(&e->hwdev);
	av_buffer_unref(&e->drmframes);
	av_buffer_unref(&e->drmdev);
	av_frame_free(&e->in);
	av_frame_free(&e->filt);
	av_packet_free(&e->pkt);
	sws_freeContext(e->sws);
	e->sws = NULL;
}

static int init_vaapi(struct nx_encoder *e, bool low_power)
{
	char args[256];
	int rc;
	e->graph = avfilter_graph_alloc();
	AVFilterContext *up, *vpp;
	if (e->dmabuf) {
		/* DRM PRIME frames -> hwmap to VAAPI (import, no copy) -> VPP to NV12 */
		if ((rc = av_hwdevice_ctx_create(&e->drmdev, AV_HWDEVICE_TYPE_DRM, "/dev/dri/renderD128", NULL, 0)) < 0)
			return rc;
		if ((rc = av_hwdevice_ctx_create_derived(&e->hwdev, AV_HWDEVICE_TYPE_VAAPI, e->drmdev, 0)) < 0)
			return rc;
		e->drmframes = av_hwframe_ctx_alloc(e->drmdev);
		AVHWFramesContext *fc = (AVHWFramesContext *)e->drmframes->data;
		fc->format = AV_PIX_FMT_DRM_PRIME;
		fc->sw_format = AV_PIX_FMT_BGR0;
		fc->width = e->w;
		fc->height = e->h;
		if ((rc = av_hwframe_ctx_init(e->drmframes)) < 0)
			return rc;
		e->src = avfilter_graph_alloc_filter(e->graph, avfilter_get_by_name("buffer"), "in");
		AVBufferSrcParameters *par = av_buffersrc_parameters_alloc();
		par->format = AV_PIX_FMT_DRM_PRIME;
		par->width = e->w;
		par->height = e->h;
		par->time_base = (AVRational){ 1, 1000 };
		par->sample_aspect_ratio = (AVRational){ 1, 1 };
		par->hw_frames_ctx = e->drmframes;
		rc = av_buffersrc_parameters_set(e->src, par);
		av_free(par);
		if (rc < 0 || (rc = avfilter_init_str(e->src, NULL)) < 0)
			return rc;
		up = avfilter_graph_alloc_filter(e->graph, avfilter_get_by_name("hwmap"), "map");
		vpp = avfilter_graph_alloc_filter(e->graph, avfilter_get_by_name("scale_vaapi"), "vpp");
		if (!up || !vpp)
			return AVERROR_FILTER_NOT_FOUND;
		up->hw_device_ctx = av_buffer_ref(e->hwdev);
		vpp->hw_device_ctx = av_buffer_ref(e->hwdev);
		if ((rc = avfilter_init_str(up, getenv("NX_HWMAP") ? getenv("NX_HWMAP") : "mode=read")) < 0)
			return rc;
	} else {
		if ((rc = av_hwdevice_ctx_create(&e->hwdev, AV_HWDEVICE_TYPE_VAAPI, "/dev/dri/renderD128", NULL, 0)) < 0)
			return rc;
		snprintf(args, sizeof(args), "video_size=%dx%d:pix_fmt=%d:time_base=1/1000:pixel_aspect=1/1",
		         e->w, e->h, AV_PIX_FMT_BGR0);
		if ((rc = avfilter_graph_create_filter(&e->src, avfilter_get_by_name("buffer"), "in", args,
		                                       NULL, e->graph)) < 0)
			return rc;
		/* hwupload needs the device before init, so build the chain by hand */
		up = avfilter_graph_alloc_filter(e->graph, avfilter_get_by_name("hwupload"), "up");
		vpp = avfilter_graph_alloc_filter(e->graph, avfilter_get_by_name("scale_vaapi"), "vpp");
		if (!up || !vpp)
			return AVERROR_FILTER_NOT_FOUND;
		up->hw_device_ctx = av_buffer_ref(e->hwdev);
		vpp->hw_device_ctx = av_buffer_ref(e->hwdev);
		if ((rc = avfilter_init_str(up, NULL)) < 0)
			return rc;
	}
	if ((rc = avfilter_graph_create_filter(&e->sink, avfilter_get_by_name("buffersink"), "out", NULL,
	                                       NULL, e->graph)) < 0)
		return rc;
	if ((rc = avfilter_init_str(vpp, getenv("NX_VPP") ? getenv("NX_VPP") : g_full ? "format=nv12:out_color_matrix=bt709:out_range=full:out_color_primaries=bt709:out_color_transfer=bt709" : "format=nv12:out_color_matrix=bt709:out_range=limited:out_color_primaries=bt709:out_color_transfer=bt709")) < 0)
		return rc;
	if ((rc = avfilter_link(e->src, 0, up, 0)) < 0 || (rc = avfilter_link(up, 0, vpp, 0)) < 0 ||
	    (rc = avfilter_link(vpp, 0, e->sink, 0)) < 0)
		return rc;
	if ((rc = avfilter_graph_config(e->graph, NULL)) < 0)
		return rc;

	const AVCodec *codec = avcodec_find_encoder_by_name("h264_vaapi");
	if (!codec)
		return AVERROR_ENCODER_NOT_FOUND;
	e->cc = avcodec_alloc_context3(codec);
	e->cc->width = e->w;
	e->cc->height = e->h;
	e->cc->time_base = (AVRational){ 1, 1000 };
	e->cc->framerate = (AVRational){ e->fps, 1 };
	e->cc->pix_fmt = AV_PIX_FMT_VAAPI;
	e->cc->hw_frames_ctx = av_buffer_ref(av_buffersink_get_hw_frames_ctx(e->sink));
	e->cc->gop_size = 600 * e->fps; /* effectively infinite; IDR on demand */
	e->cc->max_b_frames = 0;
	e->cc->profile = AV_PROFILE_H264_HIGH;
	e->cc->flags |= AV_CODEC_FLAG_LOW_DELAY;
	/* BT.709; range selectable (mstsc vs FreeRDP disagree) */
	e->cc->color_range = g_full ? AVCOL_RANGE_JPEG : AVCOL_RANGE_MPEG;
	e->cc->colorspace = AVCOL_SPC_BT709;
	e->cc->color_primaries = AVCOL_PRI_BT709;
	e->cc->color_trc = AVCOL_TRC_BT709;
	av_opt_set_int(e->cc->priv_data, "low_power", low_power, 0);
	if (g_max_mbps > 0) {
		/* VBR with a cap; one-frame VBV keeps frames small and latency low */
		av_opt_set(e->cc->priv_data, "rc_mode", "VBR", 0);
		e->cc->bit_rate = (int64_t)g_max_mbps * 1000000 * 3 / 4;
		e->cc->rc_max_rate = (int64_t)g_max_mbps * 1000000;
		e->cc->rc_buffer_size = (int)(e->cc->rc_max_rate / (e->fps ? e->fps : 60) * 4);
	} else {
		av_opt_set(e->cc->priv_data, "rc_mode", "CQP", 0);
		av_opt_set_int(e->cc->priv_data, "qp", e->qp, 0);
	}
	av_opt_set_int(e->cc->priv_data, "async_depth", 1, 0);
	av_opt_set(e->cc->priv_data, "sei", "0", 0);
	av_opt_set_int(e->cc->priv_data, "aud", 0, 0);
	if ((rc = avcodec_open2(e->cc, codec, NULL)) < 0)
		return rc;
	e->name = low_power ? "h264_vaapi (low-power VDEnc)" : "h264_vaapi";
	e->hw = true;
	return 0;
}

static int init_x264(struct nx_encoder *e)
{
	const AVCodec *codec = avcodec_find_encoder_by_name("libx264");
	if (!codec)
		return AVERROR_ENCODER_NOT_FOUND;
	e->cc = avcodec_alloc_context3(codec);
	e->cc->width = e->w;
	e->cc->height = e->h;
	e->cc->time_base = (AVRational){ 1, 1000 };
	e->cc->framerate = (AVRational){ e->fps, 1 };
	e->cc->pix_fmt = AV_PIX_FMT_YUV420P;
	e->cc->gop_size = 600 * e->fps;
	e->cc->max_b_frames = 0;
	e->cc->thread_count = 4;
	av_opt_set(e->cc->priv_data, "preset", "ultrafast", 0);
	av_opt_set(e->cc->priv_data, "tune", "zerolatency", 0);
	av_opt_set_int(e->cc->priv_data, "crf", e->qp, 0);
	int rc = avcodec_open2(e->cc, codec, NULL);
	if (rc < 0)
		return rc;
	e->sws = sws_getContext(e->w, e->h, AV_PIX_FMT_BGR0, e->w, e->h, AV_PIX_FMT_YUV420P,
	                        SWS_POINT, NULL, NULL, NULL);
	sws_setColorspaceDetails(e->sws, sws_getCoefficients(SWS_CS_ITU709), 1,
	                         sws_getCoefficients(SWS_CS_ITU709), 1, 0, 1 << 16, 1 << 16);
	e->name = "libx264 (software)";
	return 0;
}

struct nx_encoder *nx_enc_new(int width, int height, int fps, int qp, bool dmabuf)
{
	struct nx_encoder *e = calloc(1, sizeof(*e));
	e->dmabuf = dmabuf;
	e->w = width;
	e->h = height;
	e->fps = fps;
	e->qp = qp;
	int rc;
	if ((rc = init_vaapi(e, true)) < 0) {
		NX_LOG("VAAPI low-power init failed (%s), trying normal VAAPI", av_err2str(rc));
		enc_reset(e);
		if ((rc = init_vaapi(e, false)) < 0) {
			NX_LOG("VAAPI init failed (%s)", av_err2str(rc));
			if (dmabuf) { /* caller must fall back to shm frames */
				enc_reset(e);
				free(e);
				return NULL;
			}
			NX_LOG("falling back to libx264");
			enc_reset(e);
			if ((rc = init_x264(e)) < 0) {
				NX_ERR("no H.264 encoder available: %s", av_err2str(rc));
				enc_reset(e);
				free(e);
				return NULL;
			}
		}
	}
	e->in = av_frame_alloc();
	e->filt = av_frame_alloc();
	e->pkt = av_packet_alloc();
	NX_LOG("encoder: %s %dx%d qp=%d", e->name, e->w, e->h, e->qp);
	return e;
}

const char *nx_enc_name(struct nx_encoder *e) { return e->name; }
bool nx_enc_is_dmabuf(struct nx_encoder *e) { return e->dmabuf; }
int nx_enc_width(struct nx_encoder *e) { return e->w; }
int nx_enc_height(struct nx_encoder *e) { return e->h; }

static void noop_free(void *opaque, uint8_t *data) {}
static int collect(struct nx_encoder *e, uint8_t **out, size_t *out_len);

static int encode_filtered(struct nx_encoder *e, bool force_idr);

static int collect(struct nx_encoder *e, uint8_t **out, size_t *out_len)
{
	size_t len = 0;
	for (;;) {
		int rc = avcodec_receive_packet(e->cc, e->pkt);
		if (rc == AVERROR(EAGAIN) || rc == AVERROR_EOF)
			break;
		if (rc < 0)
			return rc;
		if (len + (size_t)e->pkt->size > e->out_cap) {
			e->out_cap = (len + (size_t)e->pkt->size) * 2;
			e->out = realloc(e->out, e->out_cap);
		}
		memcpy(e->out + len, e->pkt->data, (size_t)e->pkt->size);
		len += (size_t)e->pkt->size;
		av_packet_unref(e->pkt);
	}
	*out = e->out;
	*out_len = len;
	return 0;
}

int nx_enc_encode_dmabuf(struct nx_encoder *e, int fd, size_t size, uint32_t drm_format,
                         uint64_t modifier, uint32_t offset, uint32_t pitch, bool force_idr,
                         uint8_t **out, size_t *out_len)
{
	int rc;
	e->pts += 1000 / (e->fps ? e->fps : 60);
	memset(&e->desc, 0, sizeof(e->desc));
	e->desc.nb_objects = 1;
	e->desc.objects[0].fd = fd;
	e->desc.objects[0].size = size;
	e->desc.objects[0].format_modifier = modifier;
	e->desc.nb_layers = 1;
	e->desc.layers[0].format = drm_format;
	e->desc.layers[0].nb_planes = 1;
	e->desc.layers[0].planes[0].object_index = 0;
	e->desc.layers[0].planes[0].offset = offset;
	e->desc.layers[0].planes[0].pitch = pitch;
	av_frame_unref(e->in);
	e->in->format = AV_PIX_FMT_DRM_PRIME;
	e->in->width = e->w;
	e->in->height = e->h;
	e->in->data[0] = (uint8_t *)&e->desc;
	e->in->buf[0] = av_buffer_create((uint8_t *)&e->desc, sizeof(e->desc), noop_free, NULL, 0);
	e->in->hw_frames_ctx = av_buffer_ref(e->drmframes);
	e->in->pts = e->pts;
	if ((rc = av_buffersrc_add_frame_flags(e->src, e->in, 0)) < 0)
		return rc;
	if ((rc = encode_filtered(e, force_idr)) < 0)
		return rc;
	return collect(e, out, out_len);
}

static int encode_filtered(struct nx_encoder *e, bool force_idr)
{
	int rc;
	av_frame_unref(e->filt);
	if ((rc = av_buffersink_get_frame(e->sink, e->filt)) < 0)
		return rc;
	e->filt->pict_type = force_idr ? AV_PICTURE_TYPE_I : AV_PICTURE_TYPE_NONE;
	if (force_idr)
		e->filt->flags |= AV_FRAME_FLAG_KEY;
	rc = avcodec_send_frame(e->cc, e->filt);
	av_frame_unref(e->filt);
	return rc;
}

int nx_enc_encode(struct nx_encoder *e, const uint8_t *bgrx, int stride, bool force_idr,
                  uint8_t **out, size_t *out_len)
{
	int rc;
	e->pts += 1000 / (e->fps ? e->fps : 60);
	if (e->hw) {
		av_frame_unref(e->in);
		e->in->format = AV_PIX_FMT_BGR0;
		e->in->width = e->w;
		e->in->height = e->h;
		e->in->data[0] = (uint8_t *)bgrx;
		e->in->linesize[0] = stride;
		e->in->pts = e->pts;
		/* non-refcounted frame: buffersrc makes its own copy before upload */
		if ((rc = av_buffersrc_add_frame_flags(e->src, e->in, 0)) < 0)
			return rc;
		rc = encode_filtered(e, force_idr);
	} else {
		av_frame_unref(e->filt);
		e->filt->format = AV_PIX_FMT_YUV420P;
		e->filt->width = e->w;
		e->filt->height = e->h;
		if ((rc = av_frame_get_buffer(e->filt, 0)) < 0)
			return rc;
		const uint8_t *src[4] = { bgrx };
		int sstride[4] = { stride };
		sws_scale(e->sws, src, sstride, 0, e->h, e->filt->data, e->filt->linesize);
		e->filt->pts = e->pts;
		e->filt->pict_type = force_idr ? AV_PICTURE_TYPE_I : AV_PICTURE_TYPE_NONE;
		rc = avcodec_send_frame(e->cc, e->filt);
	}
	if (rc < 0)
		return rc;
	return collect(e, out, out_len);
}

void nx_enc_free(struct nx_encoder *e)
{
	if (!e)
		return;
	enc_reset(e);
	free(e->out);
	free(e);
}
