/* nexus-rdp: camera redirection, validation and request order (see camera_proto.h).
 * The sequence is the one of MS-RDPECAM 3.2 and of gnome-remote-desktop's grd-rdp-dvc-camera-device.c; unlike there the
 * device is activated only while it is used, and a stop does not wait for outstanding samples. */
#include <string.h>
#include <strings.h>
#include "camera_proto.h"

#define SEC 1000000ull
#define T_START (15 * SEC) /* a camera may take seconds to start */
#define T_STOP (3 * SEC)
#define T_FIRST (10 * SEC) /* until the first picture */
#define T_NEXT (5 * SEC)   /* between pictures */
#define T_RETRY (5 * SEC)  /* camera in use by another program, unplugged, ... */
#define SAMPLE_ERRORS_MAX 25
#define STRAYS_MAX 16
#define EXTRA_MAX 100 /* samples per second nobody asked for; a few come late after a stop */
#define RAW_MAX_BPS (10u * 1000 * 1000) /* raw pictures: bytes per second */

/* ---------- validation and choice ---------- */
static uint32_t fps_of(const CAM_MEDIA_TYPE_DESCRIPTION *t)
{
	return t->FrameRateDenominator ? t->FrameRateNumerator / t->FrameRateDenominator : 0;
}

size_t nx_cam_raw_size(const CAM_MEDIA_TYPE_DESCRIPTION *t)
{
	size_t px = (size_t)t->Width * t->Height;
	switch (t->Format) {
	case CAM_MEDIA_FORMAT_YUY2: return px * 2;
	case CAM_MEDIA_FORMAT_NV12:
	case CAM_MEDIA_FORMAT_I420: return px * 3 / 2;
	case CAM_MEDIA_FORMAT_RGB24: return px * 3;
	case CAM_MEDIA_FORMAT_RGB32: return px * 4;
	default: return 0;
	}
}

bool nx_cam_type_ok(const CAM_MEDIA_TYPE_DESCRIPTION *t)
{
	if (t->Format < CAM_MEDIA_FORMAT_H264 || t->Format > CAM_MEDIA_FORMAT_RGB32)
		return false;
	if (t->Width < 160 || t->Height < 120 || t->Width > NX_CAM_MAX_W || t->Height > NX_CAM_MAX_H ||
	    (t->Width & 1) || (t->Height & 1))
		return false;
	uint32_t f = fps_of(t);
	if (f < 5 || f > 120)
		return false;
	size_t raw = nx_cam_raw_size(t);
	return !raw || raw * f <= RAW_MAX_BPS;
}

/* higher is better: compressed before raw, then the size closest to ours from below, 20 fps or more, H.264 */
static uint64_t score(const CAM_MEDIA_TYPE_DESCRIPTION *t)
{
	uint64_t area = (uint64_t)t->Width * t->Height, s = 0;
	uint32_t f = fps_of(t);
	bool fits = t->Width <= NX_CAM_W && t->Height <= NX_CAM_H;
	if (!nx_cam_raw_size(t))
		s |= 1ull << 62;
	if (fits && area >= 640 * 360) /* larger than ours is only more data; tiny is worse than that */
		s |= 1ull << 61;
	s |= (fits ? area : (1ull << 24) - area) << 32;
	s |= (uint64_t)(f > NX_CAM_FPS ? 1 : f >= 20 ? 20 : f) << 16; /* faster cannot be slowed down */
	s |= (uint64_t)(t->Format == CAM_MEDIA_FORMAT_H264) << 8;
	return s | (f <= NX_CAM_FPS ? f : 0);
}

int nx_cam_pick(const CAM_MEDIA_TYPE_DESCRIPTION *t, size_t n)
{
	int best = -1;
	uint64_t bs = 0;
	if (n > NX_CAM_MAX_TYPES)
		n = NX_CAM_MAX_TYPES;
	for (size_t i = 0; i < n; i++) {
		if (!nx_cam_type_ok(&t[i]))
			continue;
		uint64_t s = score(&t[i]);
		if (best < 0 || s > bs) {
			best = (int)i;
			bs = s;
		}
	}
	return best;
}

bool nx_cam_sample_ok(const CAM_MEDIA_TYPE_DESCRIPTION *t, size_t len)
{
	size_t raw = nx_cam_raw_size(t);
	return raw ? len == raw : len > 0 && len <= NX_CAM_MAX_SAMPLE;
}

bool nx_cam_name_ok(const char *name)
{
	static const char *const taken[] = {
		"RDCamera_Device_Enumerator", "AUDIO_INPUT", "AUDIO_PLAYBACK_DVC", "AUDIO_PLAYBACK_LOSSY_DVC", "ECHO",
		"dwmprox", "FileRedirectorChannel", "PNPDR", "TSMF", "TSVCTKT", "URBDRC", "XPSRD", "WMSAud", "WMSDL",
		"WebAuthN_Channel", "TextInput_ServerToClientDVC", "TextInput_ClientToServerDVC",
		"cliprdr", "drdynvc", "rdpdr", "rdpsnd", "rail", "encomsp",
	};
	size_t n = name ? strnlen(name, 256) : 0;
	if (n < 1 || n > 255)
		return false;
	for (size_t i = 0; i < n; i++)
		if (name[i] <= ' ' || name[i] > '~')
			return false;
	if (!strncasecmp(name, "Microsoft::", 11))
		return false;
	for (size_t i = 0; i < sizeof(taken) / sizeof(taken[0]); i++)
		if (!strcasecmp(name, taken[i]))
			return false;
	return true;
}

/* ---------- request order ---------- */
static void go(struct nx_cam_sm *m, enum nx_cam_state st, bool sent, uint64_t deadline)
{
	m->state = sent ? st : NX_CAM_DEAD;
	m->deadline = deadline;
}
static void activate(struct nx_cam_sm *m, uint64_t now)
{
	go(m, NX_CAM_ACTIVATING, m->ops->activate(m->ud), now + T_START);
}
static void deactivate(struct nx_cam_sm *m, uint64_t now)
{
	go(m, NX_CAM_DEACTIVATING, m->ops->deactivate(m->ud), now + T_STOP);
}
static void start(struct nx_cam_sm *m, uint64_t now)
{
	go(m, NX_CAM_STARTING, m->ops->start(m->ud, m->stream, &m->type), now + T_START);
}
static void stop(struct nx_cam_sm *m, uint64_t now)
{
	m->inflight = 0;
	go(m, NX_CAM_STOPPING, m->ops->stop(m->ud), now + T_STOP);
}
/* the next colour stream's types, or none left */
static void types(struct nx_cam_sm *m, uint64_t now)
{
	if (m->cur < m->nstreams) {
		go(m, NX_CAM_TYPES, m->ops->type_list(m->ud, m->streams[m->cur]), now + T_START);
		return;
	}
	m->unusable = true;
	deactivate(m, now);
}
/* between two sample requests: a little less than the time of a picture */
static uint64_t gap(const struct nx_cam_sm *m) { return SEC * 4 / (5ull * fps_of(&m->type)); }
static void stray(struct nx_cam_sm *m)
{
	if (++m->strays > STRAYS_MAX)
		m->state = NX_CAM_DEAD;
}

void nx_cam_sm_init(struct nx_cam_sm *m, const struct nx_cam_ops *ops, void *ud)
{
	memset(m, 0, sizeof(*m));
	m->ops = ops;
	m->ud = ud;
}

void nx_cam_sm_want(struct nx_cam_sm *m, bool want, uint64_t now)
{
	if (m->want && !want && m->state != NX_CAM_OFF && m->state != NX_CAM_DEAD && m->deadline > now + T_STOP)
		m->deadline = now + T_STOP; /* starting: a client that does not answer loses its channel soon */
	m->want = want;
	nx_cam_sm_tick(m, now);
}

void nx_cam_sm_tick(struct nx_cam_sm *m, uint64_t now)
{
	switch (m->state) {
	case NX_CAM_DEAD:
		return;
	case NX_CAM_OFF:
		if (m->want && !m->unusable && now >= m->retry_at)
			activate(m, now);
		return;
	case NX_CAM_ON:
		if (!m->want) {
			stop(m, now);
			return;
		}
		if (now >= m->last_sample + (m->first_sample ? T_FIRST : T_NEXT)) {
			m->retry_at = now + T_RETRY;
			stop(m, now);
			return;
		}
		/* two at once, but not faster than the camera is supposed to be, whatever the client sends */
		while (m->inflight < NX_CAM_INFLIGHT && now + gap(m) >= m->slot) {
			m->slot = (m->slot > now ? m->slot : now) + gap(m);
			if (!m->ops->sample(m->ud, m->stream)) {
				m->state = NX_CAM_DEAD;
				return;
			}
			m->inflight++;
		}
		return;
	default:
		if (now >= m->deadline)
			m->state = NX_CAM_DEAD;
	}
}

uint64_t nx_cam_sm_next(const struct nx_cam_sm *m)
{
	uint64_t t;
	switch (m->state) {
	case NX_CAM_DEAD: return UINT64_MAX;
	case NX_CAM_OFF: return m->want && !m->unusable ? m->retry_at : UINT64_MAX;
	case NX_CAM_ON:
		t = m->last_sample + (m->first_sample ? T_FIRST : T_NEXT);
		return m->inflight < NX_CAM_INFLIGHT && m->slot - gap(m) < t ? m->slot - gap(m) : t;
	default: return m->deadline;
	}
}

void nx_cam_sm_success(struct nx_cam_sm *m, uint64_t now)
{
	switch (m->state) {
	case NX_CAM_ACTIVATING:
		if (!m->want)
			deactivate(m, now);
		else if (m->have_type)
			start(m, now);
		else
			go(m, NX_CAM_STREAMS, m->ops->stream_list(m->ud), now + T_START);
		return;
	case NX_CAM_STARTING:
		m->state = NX_CAM_ON;
		m->inflight = 0;
		m->sample_errors = 0;
		m->first_sample = true;
		m->last_sample = m->slot = now;
		break;
	case NX_CAM_STOPPING:
		if (m->want && now >= m->retry_at)
			start(m, now); /* wanted again meanwhile */
		else
			deactivate(m, now);
		return;
	case NX_CAM_DEACTIVATING:
		m->state = NX_CAM_OFF;
		break;
	default:
		stray(m);
		return;
	}
	nx_cam_sm_tick(m, now);
}

void nx_cam_sm_error(struct nx_cam_sm *m, uint64_t now)
{
	switch (m->state) {
	case NX_CAM_ACTIVATING:
		m->retry_at = now + T_RETRY;
		m->state = NX_CAM_OFF;
		return;
	case NX_CAM_STREAMS:
		m->unusable = true;
		deactivate(m, now);
		return;
	case NX_CAM_TYPES:
		m->cur++;
		types(m, now);
		return;
	case NX_CAM_STARTING:
		m->retry_at = now + T_RETRY;
		m->have_type = false; /* ask again next time */
		deactivate(m, now);
		return;
	case NX_CAM_STOPPING:
	case NX_CAM_DEACTIVATING:
		m->state = NX_CAM_DEAD;
		return;
	default:
		stray(m);
	}
}

void nx_cam_sm_streams(struct nx_cam_sm *m, const CAM_STREAM_DESCRIPTION *d, size_t n, uint64_t now)
{
	if (m->state != NX_CAM_STREAMS) {
		stray(m);
		return;
	}
	m->nstreams = m->cur = 0;
	/* colour only: the infrared stream of a face sign-in camera is no picture */
	for (size_t i = 0; i < n && i < 255 && m->nstreams < NX_CAM_MAX_STREAMS; i++)
		if ((d[i].FrameSourceTypes & CAM_STREAM_FRAME_SOURCE_TYPE_Color) && d[i].StreamCategory == CAM_STREAM_CATEGORY_Capture)
			m->streams[m->nstreams++] = (uint8_t)i;
	if (!m->want)
		deactivate(m, now);
	else
		types(m, now);
}

void nx_cam_sm_types(struct nx_cam_sm *m, const CAM_MEDIA_TYPE_DESCRIPTION *t, size_t n, uint64_t now)
{
	if (m->state != NX_CAM_TYPES) {
		stray(m);
		return;
	}
	int i = nx_cam_pick(t, n);
	if (i < 0) {
		m->cur++;
		if (m->want)
			types(m, now);
		else
			deactivate(m, now);
		return;
	}
	m->stream = m->streams[m->cur];
	m->type = t[i]; /* sent back unchanged: clients compare it with their list */
	m->have_type = true;
	if (m->want)
		start(m, now);
	else
		deactivate(m, now);
}

bool nx_cam_sm_sample(struct nx_cam_sm *m, uint8_t stream, size_t len, uint64_t now)
{
	if (m->state != NX_CAM_ON || !m->want || m->inflight <= 0 || stream != m->stream) { /* late, or never asked for */
		if (now >= m->extra_since + SEC) {
			m->extra_since = now;
			m->extra = 0;
		}
		if (++m->extra > EXTRA_MAX) {
			m->state = NX_CAM_DEAD;
			m->unusable = true;
		}
		return false;
	}
	if (!nx_cam_sample_ok(&m->type, len)) {
		nx_cam_sm_sample_error(m, stream, now);
		return false;
	}
	m->inflight--;
	m->sample_errors = 0;
	m->first_sample = false;
	m->last_sample = now;
	return true;
}

void nx_cam_sm_sample_error(struct nx_cam_sm *m, uint8_t stream, uint64_t now)
{
	if (m->state != NX_CAM_ON || m->inflight <= 0 || stream != m->stream)
		return;
	m->inflight--;
	m->slot = now + gap(m) + SEC / 5;
	if (++m->sample_errors < SAMPLE_ERRORS_MAX)
		return;
	m->retry_at = now + T_RETRY;
	stop(m, now);
}
