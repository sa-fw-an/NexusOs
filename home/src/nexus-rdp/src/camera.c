/* nexus-rdp: camera (MS-RDPECAM). The Linux side is one v4l2loopback device that is always there, so apps list it next to
 * the built-in camera. The client's camera is switched on only while an app reads that device (the module reports it) and
 * the screen is unlocked. The newest client that has a camera provides the picture; without one apps see a placeholder.
 * One thread does everything: device, channels of all clients (FreeRDP's external thread mode), decoding. The main loop
 * only tells it about clients and the lock. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <sys/eventfd.h>
#include <sys/ioctl.h>
#include <unistd.h>
#include <linux/videodev2.h>
#include <freerdp/server/rdpecam-enumerator.h>
#include <freerdp/server/rdpecam.h>
#include <freerdp/channels/wtsvc.h>
#include <winpr/synch.h>
#include <winpr/wlog.h>
#include "camera.h"
#include "camera_pic.h"
#include "camera_proto.h"
#include "peer.h"

#define DEVICE "/dev/video42" /* video_nr in dist/camera/nexus-rdp-camera.modprobe.conf */
/* v4l2loopback.c: not in a public header */
#define EVENT_CLIENT_USAGE (V4L2_EVENT_PRIVATE_START + 0x08E00000 + 1)
#define CID_KEEP_FORMAT ((V4L2_CID_USER_BASE | 0xf000) + 0)

#define BUFFERS 32      /* the most a loopback device can have (MAX_BUFFERS) */
#define MAX_DEVS 4      /* cameras per client */
#define OFF_EVERY 500000ull /* us between placeholder pictures while an app waits (Chromium gives up after 10 s) */
#define LIVE_FOR 3000000ull /* a pause of the camera shorter than this keeps the last picture */
#define REOPEN_AFTER 5000000ull

struct dev {
	struct nx_cam *cam;
	char name[256];
	CameraDeviceServerContext *ctx; /* NULL: channel closed */
	uint32_t id;
	bool up;   /* the client has accepted the channel */
	bool bad;  /* it never will */
	bool said_error;
	bool on;   /* between start and stop, for the log */
	uint64_t reopen_at;
	struct nx_cam_sm sm;
};

struct nx_cam {
	struct nx_cam *next; /* newest first; after adoption touched by the camera thread only */
	HANDLE vcm;
	char host[64];
	CamDevEnumServerContext *en;
	uint32_t en_id;
	bool en_tried, en_up;
	uint8_t version;
	struct dev devs[MAX_DEVS];
	int ndevs;
	bool closing, closed;    /* C.lock */
	struct {
		uint32_t id;
		int32_t status;
	} created[16]; /* C.lock: answers to channel requests; they may arrive before we know the id */
	unsigned ncreated;
};

static struct {
	pthread_mutex_t lock;
	pthread_cond_t cond;
	bool running, quit, locked;
	pthread_t thread;
	int efd;
	struct nx_cam *fresh; /* C.lock: handed over by the main loop */
	/* camera thread */
	struct nx_cam *cams;
	int fd;
	bool used;           /* an app reads the device */
	bool dirty;          /* the device's buffers hold a picture of the client's camera */
	struct dev *active;
	struct nx_cam_dec *dec;
	uint8_t *off, *pic;
	uint64_t last_pic, last_off;
	bool said_missing;
} C = { .lock = PTHREAD_MUTEX_INITIALIZER, .cond = PTHREAD_COND_INITIALIZER, .efd = -1, .fd = -1 };

static void kick(void)
{
	uint64_t one = 1;
	(void)!write(C.efd, &one, sizeof(one));
}

/* ---------- the device ---------- */
static int xioctl(unsigned long req, void *arg)
{
	int rc;
	do
		rc = ioctl(C.fd, req, arg);
	while (rc < 0 && errno == EINTR);
	return rc;
}

static void show(const uint8_t *pic, int times)
{
	while (times-- > 0)
		if (write(C.fd, pic, NX_CAM_BYTES) != (ssize_t)NX_CAM_BYTES) {
			static bool said;
			if (!said)
				NX_ERR("camera: cannot write to " DEVICE ": %s", strerror(errno));
			said = true;
			return;
		}
}

static bool set_format(void)
{
	struct v4l2_format f = { .type = V4L2_BUF_TYPE_VIDEO_OUTPUT };
	f.fmt.pix.width = NX_CAM_W;
	f.fmt.pix.height = NX_CAM_H;
	f.fmt.pix.pixelformat = V4L2_PIX_FMT_YUYV;
	f.fmt.pix.field = V4L2_FIELD_NONE;
	f.fmt.pix.bytesperline = NX_CAM_STRIDE;
	f.fmt.pix.sizeimage = NX_CAM_BYTES;
	return xioctl(VIDIOC_S_FMT, &f) == 0 && f.fmt.pix.width == NX_CAM_W && f.fmt.pix.height == NX_CAM_H &&
	       f.fmt.pix.pixelformat == V4L2_PIX_FMT_YUYV && f.fmt.pix.sizeimage == NX_CAM_BYTES;
}

static bool device_open(void)
{
	struct v4l2_capability cap = { 0 };
	const char *why = "is no v4l2loopback device";
	C.fd = open(DEVICE, O_RDWR | O_NONBLOCK | O_CLOEXEC);
	if (C.fd < 0) {
		if (!C.said_missing)
			NX_LOG("camera: no " DEVICE " (%s): cameras of clients are not used", strerror(errno));
		C.said_missing = true;
		return false;
	}
	if (xioctl(VIDIOC_QUERYCAP, &cap) < 0 || strncmp((const char *)cap.driver, "v4l2 loopback", sizeof(cap.driver)))
		goto fail;
	struct v4l2_control keep = { .id = CID_KEEP_FORMAT, .value = 0 };
	if (!set_format()) { /* locked to another format by hand */
		(void)xioctl(VIDIOC_S_CTRL, &keep);
		why = "does not take the picture format (in use by another program?)";
		if (!set_format())
			goto fail;
	}
	struct v4l2_streamparm sp = { .type = V4L2_BUF_TYPE_VIDEO_OUTPUT };
	sp.parm.output.timeperframe = (struct v4l2_fract){ 1, NX_CAM_FPS };
	(void)xioctl(VIDIOC_S_PARM, &sp);
	keep.value = 1; /* stays a camera for apps while this program restarts */
	(void)xioctl(VIDIOC_S_CTRL, &keep);
	show(C.off, BUFFERS); /* the first write makes this the writer */
	struct v4l2_event_subscription sub = { .type = EVENT_CLIENT_USAGE, .flags = V4L2_EVENT_SUB_FL_SEND_INITIAL };
	why = "does not report its readers (v4l2loopback older than 0.13?)";
	if (xioctl(VIDIOC_SUBSCRIBE_EVENT, &sub) < 0)
		goto fail;
	NX_LOG("camera: " DEVICE " (%.32s) is ready", (const char *)cap.card);
	return true;
fail:
	if (!C.said_missing)
		NX_ERR("camera: " DEVICE " %s: cameras of clients are not used", why);
	C.said_missing = true;
	close(C.fd);
	C.fd = -1;
	return false;
}

static void device_events(void)
{
	struct v4l2_event ev;
	while (xioctl(VIDIOC_DQEVENT, &ev) == 0)
		if (ev.type == EVENT_CLIENT_USAGE) {
			uint32_t n;
			memcpy(&n, &ev.u, sizeof(n));
			C.used = n > 0;
		}
}

/* ---------- requests of the state machine ---------- */
#define CTX(ud) (((struct dev *)(ud))->ctx)
static bool op_activate(void *ud)
{
	CAM_ACTIVATE_DEVICE_REQUEST r = { 0 };
	return CTX(ud)->ActivateDeviceRequest(CTX(ud), &r) == CHANNEL_RC_OK;
}
static bool op_deactivate(void *ud)
{
	CAM_DEACTIVATE_DEVICE_REQUEST r = { 0 };
	return CTX(ud)->DeactivateDeviceRequest(CTX(ud), &r) == CHANNEL_RC_OK;
}
static bool op_streams(void *ud)
{
	CAM_STREAM_LIST_REQUEST r = { 0 };
	return CTX(ud)->StreamListRequest(CTX(ud), &r) == CHANNEL_RC_OK;
}
static bool op_types(void *ud, uint8_t stream)
{
	CAM_MEDIA_TYPE_LIST_REQUEST r = { .StreamIndex = stream };
	return CTX(ud)->MediaTypeListRequest(CTX(ud), &r) == CHANNEL_RC_OK;
}
static bool op_start(void *ud, uint8_t stream, const CAM_MEDIA_TYPE_DESCRIPTION *t)
{
	static CAM_START_STREAMS_REQUEST r; /* 8 KB, one thread */
	nx_cam_dec_free(C.dec); /* made anew with the first sample */
	C.dec = NULL;
	memset(&r, 0, sizeof(r));
	r.N_Infos = 1;
	r.StartStreamsInfo[0].StreamIndex = stream;
	r.StartStreamsInfo[0].MediaTypeDescription = *t;
	return CTX(ud)->StartStreamsRequest(CTX(ud), &r) == CHANNEL_RC_OK;
}
static bool op_stop(void *ud)
{
	CAM_STOP_STREAMS_REQUEST r = { 0 };
	((struct dev *)ud)->on = false;
	NX_LOG("camera: off");
	return CTX(ud)->StopStreamsRequest(CTX(ud), &r) == CHANNEL_RC_OK;
}
static bool op_sample(void *ud, uint8_t stream)
{
	CAM_SAMPLE_REQUEST r = { .StreamIndex = stream };
	return CTX(ud)->SampleRequest(CTX(ud), &r) == CHANNEL_RC_OK;
}
static const struct nx_cam_ops ops = { op_activate, op_deactivate, op_streams, op_types, op_start, op_stop, op_sample };

/* ---------- device channel ---------- */
static UINT on_success(CameraDeviceServerContext *x, const CAM_SUCCESS_RESPONSE *r)
{
	static const char *const names[] = { "", "H.264", "MJPG", "YUY2", "NV12", "I420", "RGB24", "RGB32" };
	struct dev *d = x->userdata;
	const CAM_MEDIA_TYPE_DESCRIPTION *t = &d->sm.type;
	if (d->sm.state == NX_CAM_STARTING) {
		NX_LOG("camera: on, an app reads it (%s, %s %ux%u, %u fps)", d->cam->host, names[t->Format], t->Width, t->Height,
		       t->FrameRateNumerator / t->FrameRateDenominator);
		d->said_error = false;
		d->on = true;
	}
	nx_cam_sm_success(&d->sm, nx_now_us());
	return CHANNEL_RC_OK;
}
static UINT on_error(CameraDeviceServerContext *x, const CAM_ERROR_RESPONSE *r)
{
	struct dev *d = x->userdata;
	if (!d->said_error) /* a camera another program holds is tried again every few seconds */
		NX_LOG("camera: %s answers with error %u in state %d", d->cam->host, (unsigned)r->ErrorCode, (int)d->sm.state);
	d->said_error = true;
	nx_cam_sm_error(&d->sm, nx_now_us());
	return CHANNEL_RC_OK;
}
static UINT on_streams(CameraDeviceServerContext *x, const CAM_STREAM_LIST_RESPONSE *r)
{
	nx_cam_sm_streams(&((struct dev *)x->userdata)->sm, r->StreamDescriptions, r->N_Descriptions, nx_now_us());
	return CHANNEL_RC_OK;
}
static UINT on_types(CameraDeviceServerContext *x, const CAM_MEDIA_TYPE_LIST_RESPONSE *r)
{
	nx_cam_sm_types(&((struct dev *)x->userdata)->sm, r->MediaTypeDescriptions, r->N_Descriptions, nx_now_us());
	return CHANNEL_RC_OK;
}
static UINT on_sample(CameraDeviceServerContext *x, const CAM_SAMPLE_RESPONSE *r)
{
	struct dev *d = x->userdata;
	if (!nx_cam_sm_sample(&d->sm, r->StreamIndex, r->SampleSize, nx_now_us()))
		return CHANNEL_RC_OK;
	if (d != C.active || (!C.dec && !(C.dec = nx_cam_dec_new(&d->sm.type))))
		return CHANNEL_RC_OK;
	if (nx_cam_dec_feed(C.dec, r->Sample, r->SampleSize, C.pic) > 0) {
		C.dirty = true;
		show(C.pic, 1);
		C.last_pic = nx_now_us();
	}
	return CHANNEL_RC_OK; /* the next request follows in the loop */
}
static UINT on_sample_error(CameraDeviceServerContext *x, const CAM_SAMPLE_ERROR_RESPONSE *r)
{
	nx_cam_sm_sample_error(&((struct dev *)x->userdata)->sm, r->StreamIndex, nx_now_us());
	return CHANNEL_RC_OK;
}
static BOOL on_dev_id(CameraDeviceServerContext *x, UINT32 id)
{
	((struct dev *)x->userdata)->id = id;
	return TRUE;
}

/* Closing the channel ends the use of the camera on the client, whatever state it is in. */
static void dev_close(struct dev *d)
{
	if (d->ctx) {
		if (d->on)
			NX_LOG("camera: off (channel closed)");
		(void)d->ctx->Close(d->ctx);
		camera_device_server_context_free(d->ctx);
	}
	d->ctx = NULL;
	d->up = d->on = false;
	d->id = 0;
	d->bad = d->bad || d->sm.unusable; /* asked once: not again on this connection */
	d->reopen_at = nx_now_us() + REOPEN_AFTER;
	if (C.active == d)
		C.active = NULL;
}

/* Before a channel is opened FreeRDP waits up to 1 s for this event, which says that the client's channels are in use.
 * They are; without this a client that leaves right now would keep the main loop waiting for us. Opening the channel
 * queues a message, and sending that resets the event. */
static void no_wait(HANDLE vcm) { (void)SetEvent(WTSVirtualChannelManagerGetEventHandle(vcm)); }

static void dev_open(struct dev *d)
{
	d->ctx = camera_device_server_context_new(d->cam->vcm);
	if (!d->ctx) {
		d->bad = true;
		return;
	}
	nx_cam_sm_init(&d->sm, &ops, d);
	d->ctx->userdata = d; /* rdpcontext stays empty: a camera error must not end the connection */
	d->ctx->virtualChannelName = strdup(d->name);
	d->ctx->protocolVersion = d->cam->version;
	d->ctx->ChannelIdAssigned = on_dev_id;
	d->ctx->SuccessResponse = on_success;
	d->ctx->ErrorResponse = on_error;
	d->ctx->StreamListResponse = on_streams;
	d->ctx->MediaTypeListResponse = on_types;
	d->ctx->SampleResponse = on_sample;
	d->ctx->SampleErrorResponse = on_sample_error;
	no_wait(d->cam->vcm);
	if (!d->ctx->virtualChannelName || d->ctx->Initialize(d->ctx, TRUE) != CHANNEL_RC_OK ||
	    d->ctx->Open(d->ctx) != CHANNEL_RC_OK || d->ctx->Poll(d->ctx) != CHANNEL_RC_OK) {
		dev_close(d);
		d->bad = true;
	}
}

/* ---------- enumerator channel ---------- */
static UINT on_version(CamDevEnumServerContext *x, const CAM_SELECT_VERSION_REQUEST *r)
{
	struct nx_cam *c = x->userdata;
	if (c->version || !r->Header.Version)
		return CHANNEL_RC_OK;
	c->version = r->Header.Version < 2 ? r->Header.Version : 2;
	CAM_SELECT_VERSION_RESPONSE a = { .Header = { c->version, CAM_MSG_ID_SelectVersionResponse } };
	return x->SelectVersionResponse(x, &a);
}
static UINT on_added(CamDevEnumServerContext *x, const CAM_DEVICE_ADDED_NOTIFICATION *r)
{
	struct nx_cam *c = x->userdata;
	struct dev *free_dev = NULL;
	if (!c->version || !nx_cam_name_ok(r->VirtualChannelName)) {
		NX_LOG("camera: %s offers a camera with an unusable channel name: ignored", c->host);
		return CHANNEL_RC_OK;
	}
	for (int i = 0; i < c->ndevs; i++) {
		if (!strcmp(c->devs[i].name, r->VirtualChannelName))
			return CHANNEL_RC_OK;
		if (!c->devs[i].name[0] && !free_dev)
			free_dev = &c->devs[i];
	}
	if (!free_dev && c->ndevs < MAX_DEVS)
		free_dev = &c->devs[c->ndevs++];
	if (!free_dev)
		return CHANNEL_RC_OK;
	*free_dev = (struct dev){ .cam = c };
	snprintf(free_dev->name, sizeof(free_dev->name), "%s", r->VirtualChannelName);
	NX_LOG("camera: %s offers a camera", c->host);
	return CHANNEL_RC_OK;
}
static UINT on_removed(CamDevEnumServerContext *x, const CAM_DEVICE_REMOVED_NOTIFICATION *r)
{
	struct nx_cam *c = x->userdata;
	for (int i = 0; i < c->ndevs; i++)
		if (c->devs[i].name[0] && !strcmp(c->devs[i].name, r->VirtualChannelName)) {
			dev_close(&c->devs[i]);
			c->devs[i].name[0] = 0;
			NX_LOG("camera: %s has removed a camera", c->host);
		}
	return CHANNEL_RC_OK;
}
static BOOL on_en_id(CamDevEnumServerContext *x, UINT32 id)
{
	((struct nx_cam *)x->userdata)->en_id = id;
	return TRUE;
}

static void en_close(struct nx_cam *c)
{
	if (!c->en)
		return;
	(void)c->en->Close(c->en);
	cam_dev_enum_server_context_free(c->en);
	c->en = NULL;
}

static void en_open(struct nx_cam *c)
{
	c->en_tried = true;
	c->en = cam_dev_enum_server_context_new(c->vcm);
	if (!c->en)
		return;
	c->en->userdata = c;
	c->en->ChannelIdAssigned = on_en_id;
	c->en->SelectVersionRequest = on_version;
	c->en->DeviceAddedNotification = on_added;
	c->en->DeviceRemovedNotification = on_removed;
	no_wait(c->vcm);
	if (c->en->Initialize(c->en, TRUE) != CHANNEL_RC_OK || c->en->Open(c->en) != CHANNEL_RC_OK ||
	    c->en->Poll(c->en) != CHANNEL_RC_OK)
		en_close(c);
}

/* called by FreeRDP in the main loop: the client's answer to a channel request */
static BOOL on_created(void *ud, UINT32 id, INT32 status)
{
	struct nx_cam *c = ud;
	pthread_mutex_lock(&C.lock);
	c->created[c->ncreated % 16].id = id;
	c->created[c->ncreated++ % 16].status = status;
	pthread_mutex_unlock(&C.lock);
	kick();
	return TRUE;
}
/* 1 accepted, -1 refused, 0 no answer yet */
static int created(struct nx_cam *c, uint32_t id)
{
	int rc = 0;
	pthread_mutex_lock(&C.lock);
	for (int i = 0; i < 16 && id; i++)
		if (c->created[i].id == id)
			rc = c->created[i].status < 0 ? -1 : 1;
	pthread_mutex_unlock(&C.lock);
	return rc;
}

/* ---------- the thread ---------- */
static bool readable(HANDLE h) { return h && WaitForSingleObject(h, 0) == WAIT_OBJECT_0; }

/* the messages of one client; a channel that fails is closed, the connection goes on */
static void cam_messages(struct nx_cam *c)
{
	HANDLE h = NULL;
	if (c->en && !c->en_up) {
		int k = created(c, c->en_id);
		c->en_up = k > 0;
		if (k < 0) {
			NX_LOG("camera: %s does not share a camera", c->host);
			en_close(c);
		}
	}
	for (int n = 0; n < 16 && c->en && c->en->ChannelHandle(c->en, &h) && readable(h); n++)
		if (c->en->Poll(c->en) != CHANNEL_RC_OK) {
			for (int i = 0; i < c->ndevs; i++)
				dev_close(&c->devs[i]);
			c->ndevs = 0;
			en_close(c);
		}
	for (int i = 0; i < c->ndevs; i++) {
		struct dev *d = &c->devs[i];
		if (!d->ctx)
			continue;
		if (!d->up) {
			int k = created(c, d->id);
			d->up = k > 0;
			if (k < 0) {
				dev_close(d);
				d->bad = true;
				continue;
			}
		}
		for (int n = 0; n < 4 && d->ctx->ChannelHandle(d->ctx, &h) && readable(h); n++)
			if (d->ctx->Poll(d->ctx) != CHANNEL_RC_OK) {
				dev_close(d);
				break;
			}
		if (d->ctx && d->sm.state == NX_CAM_DEAD)
			dev_close(d);
	}
}

/* the first camera that works, of the newest client that has one; up: only one whose channel is open */
static struct dev *choose(bool up)
{
	for (struct nx_cam *c = C.cams; c; c = c->next)
		for (int i = 0; i < c->ndevs; i++)
			if (c->devs[i].name[0] && !c->devs[i].bad && !c->devs[i].sm.unusable && (!up || c->devs[i].up))
				return &c->devs[i];
	return NULL;
}

static void picture_off(void)
{
	nx_cam_dec_free(C.dec);
	C.dec = NULL;
	memset(C.pic, 0, NX_CAM_BYTES);
	/* a new reader starts with what is left in the buffers */
	if (C.dirty)
		show(C.off, BUFFERS);
	C.dirty = false;
	C.last_pic = 0;
	C.last_off = nx_now_us();
}

static uint64_t step(bool locked)
{
	uint64_t now = nx_now_us(), next = UINT64_MAX;
	bool on = C.used && !locked;
	/* the channel is opened in advance (that does not touch the camera); a failed one again when it is needed */
	struct dev *best = choose(false);
	if (best && !best->ctx && (best->reopen_at ? on && now >= best->reopen_at : true)) {
		dev_open(best);
		now = nx_now_us();
	}
	if (best && !best->ctx && !best->bad && on)
		next = best->reopen_at;
	best = choose(true);
	if (C.active && (!on || C.active != best)) {
		struct dev *d = C.active;
		C.active = NULL;
		if (d->ctx)
			nx_cam_sm_want(&d->sm, false, now);
		picture_off();
	}
	if (best && best->ctx && on && C.active != best) {
		C.active = best;
		nx_cam_sm_want(&best->sm, true, now);
	}
	for (struct nx_cam *c = C.cams; c; c = c->next)
		for (int i = 0; i < c->ndevs; i++) {
			struct dev *d = &c->devs[i];
			if (!d->ctx)
				continue;
			nx_cam_sm_tick(&d->sm, now);
			if (d->sm.state == NX_CAM_DEAD)
				dev_close(d);
			uint64_t t = d->ctx ? nx_cam_sm_next(&d->sm) : now;
			next = t < next ? t : next;
		}
	if (!C.active && (C.dirty || C.dec))
		picture_off();
	if (C.used && now >= C.last_pic + LIVE_FOR) {
		if (now >= C.last_off + OFF_EVERY) {
			show(C.off, 1);
			C.last_off = now;
		}
		next = C.last_off + OFF_EVERY < next ? C.last_off + OFF_EVERY : next;
	} else if (C.used) {
		next = C.last_pic + LIVE_FOR < next ? C.last_pic + LIVE_FOR : next;
	}
	return next;
}

static nfds_t add(struct pollfd *p, nfds_t n, HANDLE h)
{
	int fd = h ? GetEventFileDescriptor(h) : -1;
	if (fd >= 0)
		p[n++] = (struct pollfd){ fd, POLLIN, 0 };
	return n;
}

static void *cam_thread(void *arg)
{
	pthread_setname_np(pthread_self(), "nexus-rdp-cam");
	for (;;) {
		pthread_mutex_lock(&C.lock);
		while (C.fresh) { /* oldest first, so that the newest ends up in front */
			struct nx_cam **pp = &C.fresh;
			while ((*pp)->next)
				pp = &(*pp)->next;
			struct nx_cam *c = *pp;
			*pp = NULL;
			c->next = C.cams;
			C.cams = c;
		}
		bool quit = C.quit, locked = C.locked;
		pthread_mutex_unlock(&C.lock);
		if (quit)
			break;

		for (struct nx_cam **pp = &C.cams; *pp;) {
			struct nx_cam *c = *pp;
			pthread_mutex_lock(&C.lock);
			bool closing = c->closing;
			pthread_mutex_unlock(&C.lock);
			if (!closing) {
				if (!c->en_tried)
					en_open(c);
				cam_messages(c);
				pp = &c->next;
				continue;
			}
			for (int i = 0; i < c->ndevs; i++)
				dev_close(&c->devs[i]);
			en_close(c);
			*pp = c->next;
			pthread_mutex_lock(&C.lock);
			c->closed = true;
			pthread_cond_broadcast(&C.cond);
			pthread_mutex_unlock(&C.lock);
		}
		uint64_t next = step(locked);

		struct pollfd p[2 + NX_MAX_CONN * (1 + MAX_DEVS)];
		nfds_t n = 0;
		p[n++] = (struct pollfd){ C.efd, POLLIN, 0 };
		p[n++] = (struct pollfd){ C.fd, POLLPRI, 0 };
		for (struct nx_cam *c = C.cams; c; c = c->next) {
			HANDLE h = NULL;
			if (c->en && c->en->ChannelHandle(c->en, &h))
				n = add(p, n, h);
			for (int i = 0; i < c->ndevs; i++)
				if (c->devs[i].ctx && c->devs[i].ctx->ChannelHandle(c->devs[i].ctx, &h))
					n = add(p, n, h);
		}
		uint64_t now = nx_now_us();
		int ms = next == UINT64_MAX ? -1 : next <= now ? 0 : next - now > 60000000 ? 60000 : (int)((next - now + 999) / 1000);
		(void)poll(p, n, ms);
		if (p[0].revents) {
			uint64_t v;
			(void)!read(C.efd, &v, sizeof(v));
		}
		if (p[1].revents & POLLPRI)
			device_events();
	}
	picture_off();
	close(C.fd);
	C.fd = -1;
	return NULL;
}

/* ---------- main loop side ---------- */
void nx_cam_init(void)
{
	if (C.running)
		return;
	if (!C.off) {
		C.off = malloc(NX_CAM_BYTES);
		C.pic = calloc(1, NX_CAM_BYTES);
		if (!C.off || !C.pic)
			return;
		nx_cam_draw_off(C.off);
		if (!getenv("WLOG_LEVEL")) { /* a client that leaves or has no camera is an "error" there; we log it ourselves */
			(void)WLog_SetLogLevel(WLog_Get("com.freerdp.channels.rdpecam.server"), WLOG_OFF);
			(void)WLog_SetLogLevel(WLog_Get("com.freerdp.channels.rdpecam-enumerator.server"), WLOG_OFF);
		}
	}
	if (C.efd < 0)
		C.efd = eventfd(0, EFD_NONBLOCK | EFD_CLOEXEC);
	if (C.efd < 0 || !device_open())
		return;
	C.quit = false;
	C.running = pthread_create(&C.thread, NULL, cam_thread, NULL) == 0;
	if (!C.running) {
		close(C.fd);
		C.fd = -1;
	}
}

void nx_cam_exit(void)
{
	if (!C.running)
		return;
	pthread_mutex_lock(&C.lock);
	C.quit = true;
	pthread_mutex_unlock(&C.lock);
	kick();
	pthread_join(C.thread, NULL);
	C.running = false;
}

struct nx_cam *nx_cam_open(struct nx_peer *p)
{
	nx_cam_init(); /* the module may have been loaded since */
	if (!C.running)
		return NULL;
	struct nx_cam *c = calloc(1, sizeof(*c));
	if (!c)
		return NULL;
	c->vcm = p->vcm;
	snprintf(c->host, sizeof(c->host), "%s", p->ctx.peer->hostname);
	WTSVirtualChannelManagerSetDVCCreationCallback(p->vcm, on_created, c);
	pthread_mutex_lock(&C.lock);
	c->next = C.fresh;
	C.fresh = c;
	pthread_mutex_unlock(&C.lock);
	kick();
	return c;
}

void nx_cam_close(struct nx_cam *c)
{
	if (!c)
		return;
	WTSVirtualChannelManagerSetDVCCreationCallback(c->vcm, NULL, NULL);
	pthread_mutex_lock(&C.lock);
	c->closing = true;
	no_wait(c->vcm);
	kick();
	while (!c->closed)
		pthread_cond_wait(&C.cond, &C.lock);
	pthread_mutex_unlock(&C.lock);
	free(c);
}

void nx_cam_set_locked(bool locked)
{
	pthread_mutex_lock(&C.lock);
	C.locked = locked;
	pthread_mutex_unlock(&C.lock);
	if (C.efd >= 0)
		kick();
}
