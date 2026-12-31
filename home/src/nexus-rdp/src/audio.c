/* nexus-rdp: audio.
 * Playback: while a client listens, a PipeWire null sink "Remote Desktop" becomes the default
 * output (so the laptop stays quiet, like Windows' host), its monitor is captured as
 * 48 kHz S16 stereo in 10 ms blocks and sent over RDPSND (PCM preferred for latency).
 * Microphone: AUDIN PCM from the client feeds a PipeWire virtual source
 * "Remote Desktop Microphone", made the default input while connected. */
#define _GNU_SOURCE
#include <pthread.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/eventfd.h>
#include <sys/wait.h>
#include <unistd.h>
#include <pipewire/pipewire.h>
#include <spa/param/audio/format-utils.h>
#include <freerdp/codec/audio.h>
#include <freerdp/codec/dsp.h>
#include <freerdp/server/audin.h>
#include <freerdp/server/rdpsnd.h>
#include <winpr/synch.h>
#include <winpr/sysinfo.h>
#include "audio.h"
#include "peer.h"

#define RATE 48000
#define CH 2
#define FRAME_BYTES (CH * 2)
#define RING (RATE * FRAME_BYTES) /* 1 s */
#define AUDIO_BACKLOG (384 * 1024) /* unsent bytes above which sound is dropped (2 s of PCM) */
#define SINK_NAME "nexus-rdp"
#define MIC_NAME "nexus-rdp-mic"

extern char **environ;

struct ring {
	pthread_mutex_t m;
	uint8_t *buf;
	size_t cap, r, n;
};

static void ring_init(struct ring *g, size_t cap)
{
	pthread_mutex_init(&g->m, NULL);
	g->buf = malloc(cap);
	g->cap = cap;
	g->r = g->n = 0;
}
static void ring_put(struct ring *g, const uint8_t *d, size_t len)
{
	pthread_mutex_lock(&g->m);
	for (size_t i = 0; i < len; i++) {
		if (g->n == g->cap) { /* overflow: drop oldest (keeps latency bounded) */
			g->r = (g->r + 1) % g->cap;
			g->n--;
		}
		g->buf[(g->r + g->n) % g->cap] = d[i];
		g->n++;
	}
	pthread_mutex_unlock(&g->m);
}
static size_t ring_get(struct ring *g, uint8_t *d, size_t len)
{
	pthread_mutex_lock(&g->m);
	size_t k = len < g->n ? len : g->n;
	for (size_t i = 0; i < k; i++)
		d[i] = g->buf[(g->r + i) % g->cap];
	g->r = (g->r + k) % g->cap;
	g->n -= k;
	pthread_mutex_unlock(&g->m);
	return k;
}

static char *run_out(const char *const argv[])
{
	int p[2];
	if (pipe(p) < 0)
		return NULL;
	posix_spawn_file_actions_t fa;
	posix_spawn_file_actions_init(&fa);
	posix_spawn_file_actions_adddup2(&fa, p[1], 1);
	posix_spawn_file_actions_addclose(&fa, p[0]);
	/* everything waits for the answer: a sound server that hangs must not stop the screens too */
	const char *cmd[16] = { "timeout", "-k", "1", "3" };
	for (int i = 0; argv[i] && i < 11; i++)
		cmd[4 + i] = argv[i];
	pid_t pid;
	int rc = posix_spawnp(&pid, cmd[0], &fa, NULL, (char *const *)cmd, environ);
	posix_spawn_file_actions_destroy(&fa);
	close(p[1]);
	if (rc) {
		close(p[0]);
		return NULL;
	}
	char buf[256] = "";
	ssize_t n = read(p[0], buf, sizeof(buf) - 1);
	close(p[0]);
	waitpid(pid, NULL, 0);
	if (n < 0)
		n = 0;
	buf[n] = 0;
	buf[strcspn(buf, "\n")] = 0;
	return strdup(buf);
}

/* ---------------- shared PipeWire state ---------------- */
static struct {
	bool pw_init;
	struct pw_thread_loop *loop;
	/* playback capture */
	struct pw_stream *cap;
	struct spa_hook cap_listener;
	struct ring pcm;
	int efd;
	HANDLE ehandle;
	char *old_sink, *sink_module;
	int listeners;
	struct nx_audio *peers[NX_MAX_PEERS];
	int npeers;
	uint64_t frames_sent;
	/* microphone */
	struct pw_stream *mic;
	struct spa_hook mic_listener;
	struct ring micbuf;
	int mic_rate, mic_ch;
	char *old_source;
	int mics;
} A = { .efd = -1 };

static void ensure_pw(void)
{
	if (A.pw_init)
		return;
	pw_init(NULL, NULL);
	A.loop = pw_thread_loop_new("nexus-rdp-audio", NULL);
	pw_thread_loop_start(A.loop);
	A.pw_init = true;
}

static void on_cap_process(void *data)
{
	struct pw_buffer *b = pw_stream_dequeue_buffer(A.cap);
	if (!b)
		return;
	struct spa_buffer *buf = b->buffer;
	if (buf->datas[0].data && buf->datas[0].chunk->size) {
		const uint8_t *pcm = (const uint8_t *)buf->datas[0].data + buf->datas[0].chunk->offset;
		uint32_t len = buf->datas[0].chunk->size;
		/* Silence gate, as gnome-remote-desktop (grd-rdp-dvc-audio-playback.c: is_audio_data_empty,
		 * MAX_IDLING_TIME_US_DEFAULT 5 s): after 5 s of all-zero samples stop queueing PCM, so an
		 * idle desktop costs no main-loop wakeups, RDPSND PDUs or TLS work. The first non-zero
		 * buffer resumes at once. */
		static uint64_t silent_since;
		static bool gated;
		bool silent = true;
		for (uint32_t i = 0; i < len; i++)
			if (pcm[i]) {
				silent = false;
				break;
			}
		uint64_t now = nx_now_us();
		if (!silent) {
			silent_since = 0;
			gated = false;
		} else if (!silent_since) {
			silent_since = now;
		} else if (!gated && now - silent_since > 5000000) {
			gated = true;
		}
		if (!gated) {
			ring_put(&A.pcm, pcm, len);
			uint64_t one = 1;
			(void)!write(A.efd, &one, sizeof(one));
		}
	}
	pw_stream_queue_buffer(A.cap, b);
}
static const struct pw_stream_events cap_events = { PW_VERSION_STREAM_EVENTS, .process = on_cap_process };

/* A run that crashed or was killed leaves its null sink loaded, and it stays the default output: the computer is
 * silent for whoever sits at it, and the next run would "restore" that same dead sink. The sound server picks another
 * default by itself once the sink is gone. */
void nx_audio_cleanup(void)
{
	FILE *f = popen("timeout 5 pactl list short modules 2>/dev/null", "r");
	if (!f)
		return;
	char line[1024];
	unsigned ids[16];
	int n = 0;
	while (fgets(line, sizeof(line), f))
		if (strstr(line, "module-null-sink") && strstr(line, "sink_name=" SINK_NAME) && n < 16 &&
		    sscanf(line, "%u", &ids[n]) == 1)
			n++;
	pclose(f);
	for (int i = 0; i < n; i++) {
		char id[16];
		snprintf(id, sizeof(id), "%u", ids[i]);
		const char *unl[] = { "pactl", "unload-module", id, NULL };
		free(run_out(unl));
		NX_LOG("audio: removed a Remote Desktop sink left behind by an earlier run");
	}
}

static void capture_start(void)
{
	ensure_pw();
	if (A.efd < 0) {
		A.efd = eventfd(0, EFD_NONBLOCK | EFD_CLOEXEC);
		A.ehandle = CreateFileDescriptorEventA(NULL, FALSE, FALSE, A.efd, WINPR_FD_READ);
		ring_init(&A.pcm, RING);
	}
	/* dedicated sink as default output while a client listens */
	const char *get[] = { "pactl", "get-default-sink", NULL };
	A.old_sink = run_out(get);
	if (A.old_sink && !strcmp(A.old_sink, SINK_NAME)) { /* our own (left behind): nothing to go back to */
		free(A.old_sink);
		A.old_sink = NULL;
		nx_audio_cleanup();
	}
	const char *load[] = { "pactl", "load-module", "module-null-sink", "sink_name=" SINK_NAME,
		               "sink_properties=device.description=Remote\\ Desktop", NULL };
	A.sink_module = run_out(load);
	const char *setd[] = { "pactl", "set-default-sink", SINK_NAME, NULL };
	free(run_out(setd));
	NX_LOG("audio: default output -> Remote Desktop sink (was %s)", A.old_sink ? A.old_sink : "?");

	pw_thread_loop_lock(A.loop);
	struct pw_properties *props = pw_properties_new(
	    PW_KEY_MEDIA_TYPE, "Audio", PW_KEY_MEDIA_CATEGORY, "Capture", PW_KEY_MEDIA_ROLE, "Music",
	    PW_KEY_NODE_NAME, "nexus-rdp-playback", PW_KEY_STREAM_CAPTURE_SINK, "true",
	    PW_KEY_TARGET_OBJECT, SINK_NAME, PW_KEY_NODE_LATENCY, "480/48000", NULL);
	A.cap = pw_stream_new_simple(pw_thread_loop_get_loop(A.loop), "nexus-rdp playback", props,
	                             &cap_events, NULL);
	uint8_t pod[1024];
	struct spa_pod_builder bld = SPA_POD_BUILDER_INIT(pod, sizeof(pod));
	struct spa_audio_info_raw info = { .format = SPA_AUDIO_FORMAT_S16_LE, .rate = RATE, .channels = CH };
	const struct spa_pod *params[1] = { spa_format_audio_raw_build(&bld, SPA_PARAM_EnumFormat, &info) };
	pw_stream_connect(A.cap, PW_DIRECTION_INPUT, PW_ID_ANY,
	                  PW_STREAM_FLAG_AUTOCONNECT | PW_STREAM_FLAG_MAP_BUFFERS | PW_STREAM_FLAG_RT_PROCESS,
	                  params, 1);
	pw_thread_loop_unlock(A.loop);
}

static void capture_stop(void)
{
	if (A.cap) {
		pw_thread_loop_lock(A.loop);
		pw_stream_destroy(A.cap);
		A.cap = NULL;
		pw_thread_loop_unlock(A.loop);
	}
	if (A.old_sink && *A.old_sink) {
		const char *setd[] = { "pactl", "set-default-sink", A.old_sink, NULL };
		free(run_out(setd));
	}
	if (A.sink_module && *A.sink_module) {
		const char *unl[] = { "pactl", "unload-module", A.sink_module, NULL };
		free(run_out(unl));
	}
	NX_LOG("audio: default output restored (%s)", A.old_sink ? A.old_sink : "?");
	free(A.old_sink);
	free(A.sink_module);
	A.old_sink = A.sink_module = NULL;
}

/* ---------------- RDPSND per peer ---------------- */
struct nx_audio {
	struct nx_peer *p;
	RdpsndServerContext *ctx;
	bool active;
	AUDIO_FORMAT fmts[3];
	AUDIO_FORMAT src;
};

static void on_activated(RdpsndServerContext *ctx)
{
	struct nx_audio *a = ctx->data;
	bool again = a->active; /* a client may negotiate its formats more than once */
	/* our preference order: PCM 48k, PCM 44.1k, AAC */
	for (size_t s = 0; s < ctx->num_server_formats; s++)
		for (UINT16 i = 0; i < ctx->num_client_formats; i++)
			if (audio_format_compatible(&ctx->server_formats[s], &ctx->client_formats[i])) {
				if (ctx->SelectFormat(ctx, i) == CHANNEL_RC_OK) {
					a->active = true;
					NX_LOG("audio: %s plays %s %u Hz %u ch", a->p->ctx.peer->hostname,
					       audio_format_get_tag_string(ctx->client_formats[i].wFormatTag),
					       ctx->client_formats[i].nSamplesPerSec, ctx->client_formats[i].nChannels);
					if (!again && A.listeners++ == 0)
						capture_start();
				}
				return;
			}
	NX_ERR("audio: no common format with %s", a->p->ctx.peer->hostname);
}

struct nx_audio *nx_audio_open(struct nx_peer *p)
{
	struct nx_audio *a = calloc(1, sizeof(*a));
	a->p = p;
	a->ctx = rdpsnd_server_context_new(p->vcm);
	if (!a->ctx) {
		free(a);
		return NULL;
	}
	a->src = (AUDIO_FORMAT){ WAVE_FORMAT_PCM, CH, RATE, RATE * FRAME_BYTES, FRAME_BYTES, 16, 0, NULL };
	AUDIO_FORMAT want[3] = {
		{ WAVE_FORMAT_PCM, 2, 48000, 192000, 4, 16, 0, NULL },
		{ WAVE_FORMAT_PCM, 2, 44100, 176400, 4, 16, 0, NULL },
		{ WAVE_FORMAT_AAC_MS, 2, 48000, 192000, 4, 16, 0, NULL },
	};
	size_t n = 0;
	for (int i = 0; i < 3; i++)
		if (freerdp_dsp_supports_format(&want[i], TRUE))
			a->fmts[n++] = want[i];
	a->ctx->data = a;
	a->ctx->rdpcontext = &p->ctx;
	a->ctx->server_formats = a->fmts;
	a->ctx->num_server_formats = n;
	a->ctx->src_format = &a->src;
	a->ctx->latency = 20;
	a->ctx->Activated = on_activated;
	if (a->ctx->Initialize(a->ctx, FALSE) != CHANNEL_RC_OK) {
		a->ctx->server_formats = NULL;
		rdpsnd_server_context_free(a->ctx);
		free(a);
		return NULL;
	}
	if (A.npeers < NX_MAX_PEERS)
		A.peers[A.npeers++] = a;
	NX_LOG("audio channel open for %s (%zu formats)", p->ctx.peer->hostname, n);
	return a;
}

HANDLE nx_audio_handle(struct nx_audio *a) { return rdpsnd_server_get_event_handle(a->ctx); }
HANDLE nx_audio_pcm_handle(void) { return A.efd >= 0 && A.listeners ? A.ehandle : NULL; }

BOOL nx_audio_check(struct nx_audio *a)
{
	HANDLE h = nx_audio_handle(a);
	if (h && WaitForSingleObject(h, 0) == WAIT_OBJECT_0)
		if (rdpsnd_server_handle_messages(a->ctx) != CHANNEL_RC_OK)
			return FALSE;
	return TRUE;
}

void nx_audio_pump(void)
{
	if (A.efd < 0)
		return;
	uint64_t v;
	(void)!read(A.efd, &v, sizeof(v));
	uint8_t buf[RATE / 100 * FRAME_BYTES * 4];
	size_t got;
	while ((got = ring_get(&A.pcm, buf, sizeof(buf))) > 0) {
		size_t frames = got / FRAME_BYTES;
		UINT16 ts = (UINT16)(GetTickCount64() & 0xffff);
		for (int i = 0; i < A.npeers; i++)
			/* late sound is worse than missing sound, and a full socket would block everything */
			if (A.peers[i]->active && nx_peer_unsent(A.peers[i]->p) < AUDIO_BACKLOG)
				(void)A.peers[i]->ctx->SendSamples(A.peers[i]->ctx, buf, frames, ts);
		A.frames_sent += frames;
	}
	static uint64_t t0, f0;
	static bool said;
	uint64_t now = nx_now_us();
	if (!t0)
		t0 = now;
	if (now - t0 >= 5000000) {
		if (!said) /* once: this line every 5 s was a third of the journal */
			NX_LOG("audio: %.1f kHz of PCM sent to %d client(s), %zu ms buffered",
		       (A.frames_sent - f0) / ((now - t0) / 1e6) / 1000.0, A.listeners,
		       A.pcm.n / FRAME_BYTES * 1000 / RATE);
		said = true;
		t0 = now;
		f0 = A.frames_sent;
	}
}

void nx_audio_close(struct nx_audio *a)
{
	if (!a)
		return;
	int j = 0;
	for (int i = 0; i < A.npeers; i++)
		if (A.peers[i] != a)
			A.peers[j++] = A.peers[i];
	A.npeers = j;
	if (a->active && --A.listeners == 0)
		capture_stop();
	(void)a->ctx->Stop(a->ctx);
	a->ctx->server_formats = NULL; /* ours, not heap */
	a->ctx->src_format = NULL;
	rdpsnd_server_context_free(a->ctx);
	free(a);
}

/* ---------------- microphone (AUDIN) ---------------- */
struct nx_mic {
	struct nx_peer *p;
	audin_server_context *ctx;
	bool opened;
};

static void on_mic_process(void *data)
{
	struct pw_buffer *b = pw_stream_dequeue_buffer(A.mic);
	if (!b)
		return;
	struct spa_data *d = &b->buffer->datas[0];
	uint32_t stride = (uint32_t)A.mic_ch * 2;
	uint32_t want = d->maxsize;
	if (b->requested && b->requested * stride < want)
		want = (uint32_t)(b->requested * stride);
	size_t got = ring_get(&A.micbuf, d->data, want);
	if (got < want) /* underrun: pad with silence */
		memset((uint8_t *)d->data + got, 0, want - got);
	d->chunk->offset = 0;
	d->chunk->stride = (int32_t)stride;
	d->chunk->size = want;
	pw_stream_queue_buffer(A.mic, b);
}
static const struct pw_stream_events mic_events = { PW_VERSION_STREAM_EVENTS, .process = on_mic_process };

/* called from the audin thread */
static void mic_source_start(int rate, int ch)
{
	ensure_pw();
	free(A.micbuf.buf); /* the ring of the last connection (nothing reads it: mic_source_stop destroyed the stream) */
	A.micbuf.buf = NULL;
	ring_init(&A.micbuf, (size_t)rate * ch * 2); /* 1 s max */
	A.mic_rate = rate;
	A.mic_ch = ch;
	pw_thread_loop_lock(A.loop);
	struct pw_properties *props = pw_properties_new(
	    PW_KEY_MEDIA_TYPE, "Audio", PW_KEY_MEDIA_CLASS, "Audio/Source", PW_KEY_NODE_NAME, MIC_NAME,
	    PW_KEY_NODE_DESCRIPTION, "Remote Desktop Microphone", PW_KEY_NODE_LATENCY, "480/48000", NULL);
	A.mic = pw_stream_new_simple(pw_thread_loop_get_loop(A.loop), "nexus-rdp microphone", props,
	                             &mic_events, NULL);
	uint8_t pod[1024];
	struct spa_pod_builder bld = SPA_POD_BUILDER_INIT(pod, sizeof(pod));
	struct spa_audio_info_raw info = { .format = SPA_AUDIO_FORMAT_S16_LE, .rate = (uint32_t)rate,
		                           .channels = (uint32_t)ch };
	const struct spa_pod *params[1] = { spa_format_audio_raw_build(&bld, SPA_PARAM_EnumFormat, &info) };
	pw_stream_connect(A.mic, PW_DIRECTION_OUTPUT, PW_ID_ANY,
	                  PW_STREAM_FLAG_MAP_BUFFERS | PW_STREAM_FLAG_RT_PROCESS, params, 1);
	pw_thread_loop_unlock(A.loop);
	const char *get[] = { "pactl", "get-default-source", NULL };
	A.old_source = run_out(get);
	const char *setd[] = { "pactl", "set-default-source", MIC_NAME, NULL };
	free(run_out(setd));
	NX_LOG("mic: Remote Desktop Microphone %d Hz %d ch is the default input", rate, ch);
}

static void mic_source_stop(void)
{
	if (!A.mic)
		return;
	if (A.old_source && *A.old_source) {
		const char *setd[] = { "pactl", "set-default-source", A.old_source, NULL };
		free(run_out(setd));
	}
	free(A.old_source);
	A.old_source = NULL;
	pw_thread_loop_lock(A.loop);
	pw_stream_destroy(A.mic);
	A.mic = NULL;
	pw_thread_loop_unlock(A.loop);
	NX_LOG("mic: virtual source removed");
}

static pthread_mutex_t mic_lock = PTHREAD_MUTEX_INITIALIZER;

static UINT on_mic_data(audin_server_context *ctx, const SNDIN_DATA *data)
{
	struct nx_mic *m = ctx->userdata;
	const AUDIO_FORMAT *f = audin_server_get_negotiated_format(ctx);
	if (!f || f->wFormatTag != WAVE_FORMAT_PCM || f->wBitsPerSample != 16)
		return CHANNEL_RC_OK;
	pthread_mutex_lock(&mic_lock);
	if (!m->opened) {
		m->opened = true;
		if (A.mics++ == 0)
			mic_source_start((int)f->nSamplesPerSec, f->nChannels);
	}
	pthread_mutex_unlock(&mic_lock);
	if (A.mic && (int)f->nSamplesPerSec == A.mic_rate && f->nChannels == A.mic_ch)
		ring_put(&A.micbuf, Stream_Pointer(data->Data), Stream_GetRemainingLength(data->Data));
	return CHANNEL_RC_OK;
}

struct nx_mic *nx_mic_open(struct nx_peer *p)
{
	struct nx_mic *m = calloc(1, sizeof(*m));
	m->p = p;
	m->ctx = audin_server_context_new(p->vcm);
	if (!m->ctx) {
		free(m);
		return NULL;
	}
	m->ctx->userdata = m;
	m->ctx->rdpcontext = &p->ctx;
	m->ctx->Data = on_mic_data;
	AUDIO_FORMAT fm[3] = {
		{ WAVE_FORMAT_PCM, 1, 48000, 96000, 2, 16, 0, NULL },
		{ WAVE_FORMAT_PCM, 2, 44100, 176400, 4, 16, 0, NULL },
		{ WAVE_FORMAT_PCM, 1, 44100, 88200, 2, 16, 0, NULL },
	};
	if (!audin_server_set_formats(m->ctx, 3, fm) || !m->ctx->Open(m->ctx)) {
		audin_server_context_free(m->ctx);
		free(m);
		return NULL;
	}
	NX_LOG("mic channel open for %s", p->ctx.peer->hostname);
	return m;
}

void nx_mic_close(struct nx_mic *m)
{
	if (!m)
		return;
	if (m->ctx->IsOpen(m->ctx))
		(void)m->ctx->Close(m->ctx);
	audin_server_context_free(m->ctx);
	pthread_mutex_lock(&mic_lock);
	if (m->opened && --A.mics == 0)
		mic_source_stop();
	pthread_mutex_unlock(&mic_lock);
	free(m);
}
