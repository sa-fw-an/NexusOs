/* fidelity of the progressive (moving) and planar (still) paths vs the captured pixels,
 * decoded with FreeRDP's own decoders. Usage: compare-codecs image.png */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <freerdp/codec/color.h>
#include <freerdp/codec/planar.h>
#include <freerdp/codec/progressive.h>
#include <freerdp/codec/region.h>
#include <winpr/image.h>

static void report(const char *name, const uint8_t *a, const uint8_t *b, int w, int h, size_t bytes)
{
	double ae[3] = { 0 }, se[3] = { 0 };
	int mx = 0;
	for (size_t i = 0; i < (size_t)w * h; i++)
		for (int c = 0; c < 3; c++) {
			int d = b[i * 4 + c] - a[i * 4 + c];
			ae[c] += abs(d);
			se[c] += d;
			if (abs(d) > mx)
				mx = abs(d);
		}
	double n = (double)w * h;
	printf("%-12s %8zu KB  mean|d| B %.3f G %.3f R %.3f  mean d B %+.3f G %+.3f R %+.3f  max %d\n", name,
	       bytes / 1024, ae[0] / n, ae[1] / n, ae[2] / n, se[0] / n, se[1] / n, se[2] / n, mx);
}

int main(int argc, char **argv)
{
	wImage *img = winpr_image_new();
	if (argc < 2 || winpr_image_read(img, argv[1]) <= 0)
		return 1;
	int w = (int)img->width & ~63, h = (int)img->height & ~63;
	uint8_t *src = malloc((size_t)w * h * 4), *out = calloc((size_t)w * h, 4);
	for (int y = 0; y < h; y++)
		for (int x = 0; x < w; x++) {
			const uint8_t *s = img->data + (size_t)y * img->scanline + (size_t)x * img->bytesPerPixel;
			uint8_t *d = src + ((size_t)y * w + x) * 4;
			d[0] = s[0]; d[1] = s[1]; d[2] = s[2]; d[3] = 0x37; /* junk X byte, as from capture */
		}
	/* progressive */
	PROGRESSIVE_CONTEXT *pe = progressive_context_new(TRUE), *pd = progressive_context_new(FALSE);
	REGION16 reg;
	region16_init(&reg);
	RECTANGLE_16 all = { 0, 0, (UINT16)w, (UINT16)h };
	region16_union_rect(&reg, &reg, &all);
	BYTE *data = NULL;
	UINT32 len = 0;
	progressive_compress(pe, src, (UINT32)(w * 4 * h), PIXEL_FORMAT_BGRX32, (UINT32)w, (UINT32)h, (UINT32)w * 4, &reg, &data, &len);
	progressive_create_surface_context(pd, 1, (UINT32)w, (UINT32)h);
	REGION16 inv;
	region16_init(&inv);
	int rc = progressive_decompress(pd, data, len, out, PIXEL_FORMAT_BGRX32, (UINT32)w * 4, 0, 0, &inv, 1, 1);
	if (rc < 0)
		printf("progressive decode rc %d\n", rc);
	report("progressive", src, out, w, h, len);
	/* planar 64x64 tiles, same flags as the server */
	BITMAP_PLANAR_CONTEXT *ce = freerdp_bitmap_planar_context_new(PLANAR_FORMAT_HEADER_RLE, 64, 64);
	BITMAP_PLANAR_CONTEXT *cd = freerdp_bitmap_planar_context_new(0, 64, 64);
	memset(out, 0, (size_t)w * h * 4);
	size_t total = 0;
	int hdr_or = 0;
	for (int ty = 0; ty < h; ty += 64)
		for (int tx = 0; tx < w; tx += 64) {
			freerdp_bitmap_planar_context_reset(ce, 64, 64);
			freerdp_planar_topdown_image(ce, TRUE);
			UINT32 l = 0;
			BYTE *d = freerdp_bitmap_compress_planar(ce, src + ((size_t)ty * w + tx) * 4, PIXEL_FORMAT_BGRX32, 64, 64,
			                                         (UINT32)w * 4, NULL, &l);
			hdr_or |= d[0];
			total += l;
			freerdp_bitmap_planar_context_reset(cd, 64, 64);
			if (!freerdp_bitmap_decompress_planar(cd, d, l, 64, 64, out + ((size_t)ty * w + tx) * 4,
			                                      PIXEL_FORMAT_BGRX32, (UINT32)w * 4, 0, 0, 64, 64, FALSE))
				printf("planar decode failed at %d,%d\n", tx, ty);
			free(d);
		}
	report("planar", src, out, w, h, total);
	{ /* what alpha does a client that honours the alpha plane see? */
		freerdp_bitmap_planar_context_reset(ce, 64, 64);
		freerdp_planar_topdown_image(ce, TRUE);
		UINT32 l = 0;
		BYTE *d = freerdp_bitmap_compress_planar(ce, src, PIXEL_FORMAT_BGRX32, 64, 64, (UINT32)w * 4, NULL, &l);
		uint8_t t[64 * 64 * 4];
		freerdp_bitmap_planar_context_reset(cd, 64, 64);
		(void)freerdp_bitmap_decompress_planar(cd, d, l, 64, 64, t, PIXEL_FORMAT_BGRA32, 256, 0, 0, 64, 64, FALSE);
		printf("planar tile decoded as BGRA: alpha[0]=0x%02x alpha[100]=0x%02x (header 0x%02x)\n", t[3], t[403], d[0]);
		free(d);
	}
	printf("planar header bits seen: 0x%02x (CLL=%d CS=%d RLE=%d NA=%d)\n", hdr_or, hdr_or & 7,
	       !!(hdr_or & PLANAR_FORMAT_HEADER_CS), !!(hdr_or & PLANAR_FORMAT_HEADER_RLE), !!(hdr_or & PLANAR_FORMAT_HEADER_NA));
	return 0;
}
