/* nexus-rdp: camera redirection (MS-RDPECAM), the part without channels and devices: which data of the client is
 * acceptable, which picture format to ask for, and the order of the requests. Unit test: tests/test_camera.c. */
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <freerdp/channels/rdpecam.h>

/* the Linux side always has this one format, whatever the client's camera delivers: apps keep their device */
#define NX_CAM_W 1280
#define NX_CAM_H 720
#define NX_CAM_FPS 30
#define NX_CAM_MAX_W 1920 /* larger pictures are refused */
#define NX_CAM_MAX_H 1088
#define NX_CAM_MAX_SAMPLE (8u * 1024 * 1024)
#define NX_CAM_MAX_TYPES 1024 /* entries of a media type list that are looked at */
#define NX_CAM_MAX_STREAMS 8
#define NX_CAM_INFLIGHT 2 /* sample requests under way: more than one, or the round trip limits the frame rate */

bool nx_cam_type_ok(const CAM_MEDIA_TYPE_DESCRIPTION *t);
/* index of the best type for NX_CAM_W x NX_CAM_H, -1: none is usable */
int nx_cam_pick(const CAM_MEDIA_TYPE_DESCRIPTION *t, size_t n);
/* bytes of one picture of a raw format, 0 for compressed ones */
size_t nx_cam_raw_size(const CAM_MEDIA_TYPE_DESCRIPTION *t);
bool nx_cam_sample_ok(const CAM_MEDIA_TYPE_DESCRIPTION *t, size_t len);
/* channel names come from the client and the server opens them: nothing that belongs to another channel */
bool nx_cam_name_ok(const char *name);

/* Requests to the client's camera. Success and error responses do not say what they answer, so only one request is
 * under way at a time (sample requests apart). The camera is on between start and stop only. */
struct nx_cam_ops {
	bool (*activate)(void *ud);
	bool (*deactivate)(void *ud);
	bool (*stream_list)(void *ud);
	bool (*type_list)(void *ud, uint8_t stream);
	bool (*start)(void *ud, uint8_t stream, const CAM_MEDIA_TYPE_DESCRIPTION *t);
	bool (*stop)(void *ud);
	bool (*sample)(void *ud, uint8_t stream);
};

enum nx_cam_state {
	NX_CAM_OFF,
	NX_CAM_ACTIVATING,
	NX_CAM_STREAMS,
	NX_CAM_TYPES,
	NX_CAM_STARTING,
	NX_CAM_ON,
	NX_CAM_STOPPING,
	NX_CAM_DEACTIVATING,
	NX_CAM_DEAD, /* no sensible answer any more: close the channel, which switches the camera off too */
};

struct nx_cam_sm {
	const struct nx_cam_ops *ops;
	void *ud;
	enum nx_cam_state state;
	bool want, unusable; /* unusable: no colour stream with an acceptable format, or a client that floods us */
	uint8_t streams[NX_CAM_MAX_STREAMS];
	int nstreams, cur;
	bool have_type;
	uint8_t stream;
	CAM_MEDIA_TYPE_DESCRIPTION type;
	int inflight;
	unsigned sample_errors, strays, extra;
	uint64_t extra_since;
	uint64_t deadline, retry_at, last_sample, slot; /* us, CLOCK_MONOTONIC */
	bool first_sample;
};

void nx_cam_sm_init(struct nx_cam_sm *m, const struct nx_cam_ops *ops, void *ud);
void nx_cam_sm_want(struct nx_cam_sm *m, bool want, uint64_t now);
void nx_cam_sm_success(struct nx_cam_sm *m, uint64_t now);
void nx_cam_sm_error(struct nx_cam_sm *m, uint64_t now);
void nx_cam_sm_streams(struct nx_cam_sm *m, const CAM_STREAM_DESCRIPTION *d, size_t n, uint64_t now);
void nx_cam_sm_types(struct nx_cam_sm *m, const CAM_MEDIA_TYPE_DESCRIPTION *t, size_t n, uint64_t now);
/* true: decode this sample, then call nx_cam_sm_tick for the next request */
bool nx_cam_sm_sample(struct nx_cam_sm *m, uint8_t stream, size_t len, uint64_t now);
void nx_cam_sm_sample_error(struct nx_cam_sm *m, uint8_t stream, uint64_t now);
void nx_cam_sm_tick(struct nx_cam_sm *m, uint64_t now);
/* time of the next tick, UINT64_MAX: none needed */
uint64_t nx_cam_sm_next(const struct nx_cam_sm *m);
