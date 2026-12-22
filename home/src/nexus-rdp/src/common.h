/* nexus-rdp: shared helpers */
#pragma once
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <time.h>

#define NX_LOG(fmt, ...) fprintf(stderr, "[nexus-rdp] " fmt "\n", ##__VA_ARGS__)
#define NX_ERR(fmt, ...) fprintf(stderr, "[nexus-rdp] ERROR: " fmt "\n", ##__VA_ARGS__)

static inline uint64_t nx_now_us(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (uint64_t)ts.tv_sec * 1000000ull + (uint64_t)ts.tv_nsec / 1000;
}

struct nx_rect {
	int x, y, w, h;
};

#define NX_MAX_DAMAGE 32
