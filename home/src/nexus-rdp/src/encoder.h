/* nexus-rdp: H.264 encoder interface (VAAPI via libavcodec, x264 fallback) */
#pragma once
#include <stddef.h>
#include "common.h"

struct nx_encoder;
/* dmabuf=true: input frames are DRM PRIME XRGB8888 dmabufs (zero-copy into VAAPI) */
struct nx_encoder *nx_enc_new(int width, int height, int fps, int qp, bool dmabuf);
/* 0 = constant quality (CQP); otherwise VBR capped at this many Mbit/s (all new encoders) */
void nx_enc_set_max_mbps(int mbps);
void nx_enc_set_full_range(bool full);
/* encode one BGRX frame; *out stays valid until the next call. Returns 0 on success */
int nx_enc_encode(struct nx_encoder *e, const uint8_t *bgrx, int stride, bool force_idr,
                  uint8_t **out, size_t *out_len);
int nx_enc_encode_dmabuf(struct nx_encoder *e, int fd, size_t size, uint32_t drm_format,
                         uint64_t modifier, uint32_t offset, uint32_t pitch, bool force_idr,
                         uint8_t **out, size_t *out_len);
bool nx_enc_is_dmabuf(struct nx_encoder *e);
int nx_enc_width(struct nx_encoder *e);
int nx_enc_height(struct nx_encoder *e);
const char *nx_enc_name(struct nx_encoder *e);
void nx_enc_free(struct nx_encoder *e);
