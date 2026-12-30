/* colour fidelity: our VAAPI encode -> FreeRDP's own AVC420 decoder (what clients use) -> diff */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <freerdp/codec/color.h>
#include <freerdp/codec/h264.h>
#include <winpr/image.h>
#include "encoder.h"
#include <fcntl.h>
#include <unistd.h>
#include <gbm.h>
#include <drm_fourcc.h>
int main(int argc, char **argv)
{
	wImage *img = winpr_image_new();
	if (winpr_image_read(img, argv[1]) <= 0)
		return 1;
	int w = (int)img->width & ~15, h = (int)img->height & ~15;
	uint8_t *src = malloc((size_t)w * h * 4);
	for (int y = 0; y < h; y++)
		for (int x = 0; x < w; x++) {
			const uint8_t *s = img->data + (size_t)y * img->scanline + (size_t)x * img->bytesPerPixel;
			uint8_t *d = src + ((size_t)y * w + x) * 4;
			d[0] = s[0]; d[1] = s[1]; d[2] = s[2]; d[3] = 255;
		}
	if (getenv("NX_FULL")) nx_enc_set_full_range(true);
	bool dma = getenv("NX_DMABUF") != NULL;
	struct nx_encoder *e = nx_enc_new(w, h, 60, 22, dma);
	uint8_t *bs; size_t len;
	if (!e) return 2;
	if (dma) { /* the live capture path: GBM linear BO -> DRM PRIME -> hwmap -> VPP */
		int dfd = open("/dev/dri/renderD128", O_RDWR);
		struct gbm_device *gd = gbm_create_device(dfd);
		struct gbm_bo *bo = gbm_bo_create(gd, (uint32_t)w, (uint32_t)h, GBM_FORMAT_XRGB8888, GBM_BO_USE_LINEAR | GBM_BO_USE_RENDERING);
		uint32_t pitch; void *mapd = NULL;
		uint8_t *m = gbm_bo_map(bo, 0, 0, (uint32_t)w, (uint32_t)h, GBM_BO_TRANSFER_WRITE, &pitch, &mapd);
		for (int y = 0; y < h; y++) memcpy(m + (size_t)y * pitch, src + (size_t)y * w * 4, (size_t)w * 4);
		gbm_bo_unmap(bo, mapd);
		int fd = gbm_bo_get_fd(bo);
		uint32_t st = gbm_bo_get_stride(bo);
		if (nx_enc_encode_dmabuf(e, fd, (size_t)st * h, DRM_FORMAT_XRGB8888, DRM_FORMAT_MOD_LINEAR, 0, st, true, &bs, &len) < 0) return 3;
	} else if (nx_enc_encode(e, src, w * 4, true, &bs, &len) < 0) return 2;
	if (getenv("NX_DUMP")) { FILE *df = fopen(getenv("NX_DUMP"), "wb"); fwrite(bs, 1, len, df); fclose(df); }
	printf("%s: %dx%d encoded %zu bytes with %s\n", argv[1], w, h, len, nx_enc_name(e));
	H264_CONTEXT *dec = h264_context_new(FALSE);
	h264_context_reset(dec, (UINT32)w, (UINT32)h);
	uint8_t *out = calloc((size_t)w * h, 4);
	RECTANGLE_16 r = { 0, 0, (UINT16)w, (UINT16)h };
	INT32 rc = avc420_decompress(dec, bs, (UINT32)len, out, PIXEL_FORMAT_BGRX32, (UINT32)w * 4, (UINT32)w, (UINT32)h, &r, 1);
	double err[3] = { 0 }, mean_s[3] = { 0 }, mean_d[3] = { 0 };
	for (size_t i = 0; i < (size_t)w * h; i++)
		for (int c = 0; c < 3; c++) {
			int a = src[i * 4 + c], b = out[i * 4 + c];
			err[c] += abs(a - b); mean_s[c] += a; mean_d[c] += b;
		}
	double n = (double)w * h;
	printf("decode rc %d; mean abs error B/G/R: %.2f %.2f %.2f; mean src %.1f/%.1f/%.1f vs decoded %.1f/%.1f/%.1f\n", rc,
	       err[0] / n, err[1] / n, err[2] / n, mean_s[0] / n, mean_s[1] / n, mean_s[2] / n, mean_d[0] / n, mean_d[1] / n, mean_d[2] / n);
	return 0;
}
