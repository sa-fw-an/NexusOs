/* encoder cost bench (offline, no compositor): N frames through the live zero-copy path
 * (GBM LINEAR dmabuf -> hwmap -> scale_vaapi -> h264_vaapi), CPU ms and wall ms per frame.
 *   bench-enc W H N            env: NX_VPP (vpp args), NX_HWMAP (hwmap args), NX_FULL=1 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/resource.h>
#include <gbm.h>
#include <drm_fourcc.h>
#include "encoder.h"
static double cpu_ms(void)
{
	struct rusage r;
	getrusage(RUSAGE_SELF, &r);
	return (r.ru_utime.tv_sec + r.ru_stime.tv_sec) * 1e3 + (r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e3;
}
int main(int argc, char **argv)
{
	int w = argc > 1 ? atoi(argv[1]) : 1920, h = argc > 2 ? atoi(argv[2]) : 1200, n = argc > 3 ? atoi(argv[3]) : 120;
	if (getenv("NX_FULL")) nx_enc_set_full_range(true);
	int dfd = open("/dev/dri/renderD128", O_RDWR | O_CLOEXEC);
	struct gbm_device *g = gbm_create_device(dfd);
	uint64_t mod = DRM_FORMAT_MOD_LINEAR;
	struct gbm_bo *bo = gbm_bo_create_with_modifiers2(g, w, h, DRM_FORMAT_XRGB8888, &mod, 1, GBM_BO_USE_RENDERING);
	if (!bo) { fprintf(stderr, "no bo\n"); return 1; }
	uint32_t st = 0; void *md = NULL;
	uint8_t *p = gbm_bo_map(bo, 0, 0, w, h, GBM_BO_TRANSFER_WRITE, &st, &md);
	for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) { uint8_t *d = p + (size_t)y * st + x * 4; d[0] = x; d[1] = y; d[2] = x ^ y; d[3] = 255; }
	gbm_bo_unmap(bo, md);
	int fd = gbm_bo_get_fd(bo);
	struct nx_encoder *e = nx_enc_new(w, h, 30, 22, true);
	if (!e) return 2;
	uint8_t *bs; size_t len, total = 0;
	nx_enc_encode_dmabuf(e, fd, (size_t)st * h, DRM_FORMAT_XRGB8888, DRM_FORMAT_MOD_LINEAR, 0, st, true, &bs, &len); /* warm-up IDR */
	double c0 = cpu_ms(); uint64_t t0 = nx_now_us();
	for (int i = 0; i < n; i++) {
		if (nx_enc_encode_dmabuf(e, fd, (size_t)st * h, DRM_FORMAT_XRGB8888, DRM_FORMAT_MOD_LINEAR, 0, st, false, &bs, &len) < 0) return 3;
		total += len;
	}
	double c1 = cpu_ms(); uint64_t t1 = nx_now_us();
	printf("%s %dx%d x%d: cpu %.2f ms/frame, wall %.2f ms/frame, %.1f KB/frame  [vpp=%s hwmap=%s]\n", nx_enc_name(e), w, h, n,
	       (c1 - c0) / n, (t1 - t0) / 1000.0 / n, total / 1024.0 / n, getenv("NX_VPP") ? getenv("NX_VPP") : "default",
	       getenv("NX_HWMAP") ? getenv("NX_HWMAP") : "mode=read");
	nx_enc_free(e);
	return 0;
}
