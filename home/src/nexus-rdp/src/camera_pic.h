/* nexus-rdp: pictures of the client's camera -> YUY2 of NX_CAM_W x NX_CAM_H */
#pragma once
#include "camera_proto.h"

#define NX_CAM_STRIDE (NX_CAM_W * 2)
#define NX_CAM_BYTES ((size_t)NX_CAM_STRIDE * NX_CAM_H)

struct nx_cam_dec;
struct nx_cam_dec *nx_cam_dec_new(const CAM_MEDIA_TYPE_DESCRIPTION *t);
void nx_cam_dec_free(struct nx_cam_dec *d);
/* one sample; 1: out holds a new picture, 0: none yet, -1: not decodable */
int nx_cam_dec_feed(struct nx_cam_dec *d, const uint8_t *data, size_t len, uint8_t *out);
/* what apps see while there is no picture: a crossed-out camera on dark grey */
void nx_cam_draw_off(uint8_t *out);
