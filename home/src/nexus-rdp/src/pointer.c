/* nexus-rdp: native client-side cursor (RDP pointer updates, cached) */
#include <stdlib.h>
#include <string.h>
#include <freerdp/pointer.h>
#include <freerdp/update.h>
#include "peer.h"

void nx_pointer_send(struct nx_peer *p, const struct nx_cursor_state *c)
{
	rdpPointerUpdate *pu = p->ctx.update->pointer;
	if (!c->visible || !c->argb || c->w <= 0) {
		if (!p->cursor_hidden) {
			POINTER_SYSTEM_UPDATE sys = { SYSPTR_NULL };
			(void)pu->PointerSystem(&p->ctx, &sys);
			p->cursor_hidden = true;
		}
		return;
	}
	p->cursor_hidden = false;
	uint32_t cache = p->ptr_cache_size ? p->ptr_cache_size : 1;
	if (cache > NX_PTR_CACHE)
		cache = NX_PTR_CACHE;
	for (uint32_t i = 0; i < cache; i++)
		if (p->ptr_hash[i] == c->hash && c->hash) {
			POINTER_CACHED_UPDATE cu = { i };
			(void)pu->PointerCached(&p->ctx, &cu);
			return;
		}
	int w = c->w, h = c->h;
	int maxdim = p->large_ptr ? 384 : 96;
	if (w > maxdim) w = maxdim;
	if (h > maxdim) h = maxdim;
	/* 32 bpp XOR mask with straight alpha + 1 bpp AND mask (transparent pixels), bottom-up rows */
	size_t xor_len = (size_t)w * h * 4;
	size_t and_stride = (((size_t)w + 15) / 16) * 2;
	size_t and_len = and_stride * h;
	uint8_t *xorm = malloc(xor_len), *andm = calloc(1, and_len);
	if (!xorm || !andm) {
		free(xorm);
		free(andm);
		return;
	}
	for (int y = 0; y < h; y++) {
		const uint8_t *src = c->argb + (size_t)y * c->w * 4;
		uint8_t *dst = xorm + (size_t)(h - 1 - y) * w * 4;
		for (int x = 0; x < w; x++, src += 4, dst += 4) {
			uint8_t a = src[3]; /* wl_shm ARGB is premultiplied; RDP wants straight alpha */
			if (a == 0) {
				dst[0] = dst[1] = dst[2] = dst[3] = 0;
				/* AND bit 1 + XOR 0 = transparent even for clients that ignore alpha */
				andm[(size_t)(h - 1 - y) * and_stride + x / 8] |= (uint8_t)(0x80 >> (x % 8));
			} else if (a == 255) {
				memcpy(dst, src, 4);
			} else {
				for (int k = 0; k < 3; k++) {
					unsigned v = src[k] * 255u / a;
					dst[k] = (uint8_t)(v > 255 ? 255 : v);
				}
				dst[3] = a;
			}
		}
	}
	uint32_t idx = p->ptr_next++ % cache;
	p->ptr_hash[idx] = c->hash;
	if (w <= 96 && h <= 96) {
		POINTER_NEW_UPDATE nu = { .xorBpp = 32,
			                  .colorPtrAttr = { .cacheIndex = (UINT16)idx,
			                                    .hotSpotX = (UINT16)(c->hot_x < w ? c->hot_x : 0),
			                                    .hotSpotY = (UINT16)(c->hot_y < h ? c->hot_y : 0),
			                                    .width = (UINT16)w,
			                                    .height = (UINT16)h,
			                                    .lengthAndMask = (UINT16)and_len,
			                                    .lengthXorMask = (UINT16)xor_len,
			                                    .xorMaskData = xorm,
			                                    .andMaskData = andm } };
		(void)pu->PointerNew(&p->ctx, &nu);
	} else {
		POINTER_LARGE_UPDATE lu = { .xorBpp = 32, .cacheIndex = (UINT16)idx,
			                    .hotSpotX = (UINT16)c->hot_x, .hotSpotY = (UINT16)c->hot_y,
			                    .width = (UINT16)w, .height = (UINT16)h,
			                    .lengthAndMask = (UINT32)and_len, .lengthXorMask = (UINT32)xor_len,
			                    .xorMaskData = xorm, .andMaskData = andm };
		(void)pu->PointerLarge(&p->ctx, &lu);
	}
	free(xorm);
	free(andm);
}
