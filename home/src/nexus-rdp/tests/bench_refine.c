/* compare planar vs progressive for still-screen refinement */
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <freerdp/codec/color.h>
#include <freerdp/codec/planar.h>
#include <freerdp/codec/progressive.h>
#include <freerdp/codec/region.h>
#include <winpr/image.h>
static double ms(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1e3 + t.tv_nsec / 1e6; }
int main(int argc, char **argv)
{
	wImage *img = winpr_image_new();
	if (winpr_image_read(img, argv[1]) <= 0) return 1;
	UINT32 w = img->width & ~63u, h = img->height & ~63u, st = img->scanline;
	printf("%s %ux%u bpp %u\n", argv[1], w, h, img->bitsPerPixel);
	BITMAP_PLANAR_CONTEXT *pl = freerdp_bitmap_planar_context_new(PLANAR_FORMAT_HEADER_RLE, 256, 256);
	double t0 = ms(); size_t tot = 0;
	for (UINT32 y = 0; y < h; y += 256) for (UINT32 x = 0; x < w; x += 256) {
		UINT32 tw = w - x < 256 ? w - x : 256, th = h - y < 256 ? h - y : 256, len = 0;
		freerdp_bitmap_planar_context_reset(pl, tw, th);
		freerdp_planar_topdown_image(pl, TRUE);
		BYTE *d = freerdp_bitmap_compress_planar(pl, img->data + y * st + x * 4, PIXEL_FORMAT_BGRX32, tw, th, st, NULL, &len);
		tot += len; free(d);
	}
	printf("planar:      %7.1f KB %6.1f ms\n", tot / 1024.0, ms() - t0);
	PROGRESSIVE_CONTEXT *pr = progressive_context_new(TRUE);
	REGION16 r; region16_init(&r); RECTANGLE_16 rc = { 0, 0, (UINT16)w, (UINT16)h }; region16_union_rect(&r, &r, &rc);
	BYTE *out = NULL; UINT32 olen = 0;
	t0 = ms();
	int rr = progressive_compress(pr, img->data, st * h, PIXEL_FORMAT_BGRX32, w, h, st, &r, &out, &olen);
	printf("progressive: %7.1f KB %6.1f ms (rc %d)\n", olen / 1024.0, ms() - t0, rr);
	return 0;
}
