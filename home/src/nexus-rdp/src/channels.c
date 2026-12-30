/* nexus-rdp: channel dispatcher (clipboard, audio, mic, camera, touch) */
#include <freerdp/channels/cliprdr.h>
#include <freerdp/channels/rdpsnd.h>
#include <winpr/wtsapi.h>
#include <freerdp/channels/wtsvc.h>
#include "audio.h"
#include "camera.h"
#include "channels.h"
#include "clip.h"
#include "peer.h"
#include "touch.h"

void nx_channels_activated(struct nx_peer *p)
{
	if (!p->clip && !p->clip_tried && p->srv->cfg.clipboard &&
	    WTSVirtualChannelManagerIsChannelJoined(p->vcm, CLIPRDR_SVC_CHANNEL_NAME)) {
		p->clip_tried = true;
		p->clip = nx_clip_open(p);
	}
	if (!p->audio && !p->audio_tried && p->srv->cfg.audio &&
	    WTSVirtualChannelManagerIsChannelJoined(p->vcm, RDPSND_CHANNEL_NAME)) {
		p->audio_tried = true;
		p->audio = nx_audio_open(p);
	}
}

void nx_channels_dynvc_ready(struct nx_peer *p)
{
	if (!p->mic && !p->mic_tried && p->srv->cfg.mic &&
	    freerdp_settings_get_bool(p->ctx.settings, FreeRDP_AudioCapture)) {
		p->mic_tried = true;
		p->mic = nx_mic_open(p);
	}
	if (!p->cam && !p->cam_tried && p->srv->cfg.camera) {
		p->cam_tried = true;
		p->cam = nx_cam_open(p);
	}
	if (!p->touch && !p->touch_tried) {
		p->touch_tried = true;
		p->touch = nx_touch_open(p);
	}
}

DWORD nx_channels_handles(struct nx_peer *p, HANDLE *h, DWORD max)
{
	DWORD n = 0;
	if (p->clip && n < max)
		h[n++] = nx_clip_handle(p->clip);
	if (p->audio && n < max) {
		HANDLE a = nx_audio_handle(p->audio);
		if (a)
			h[n++] = a;
	}
	if (p->touch && n < max) {
		HANDLE t = nx_touch_handle(p->touch);
		if (t)
			h[n++] = t;
	}
	return n;
}

BOOL nx_channels_check(struct nx_peer *p)
{
	if (p->clip && !nx_clip_check(p->clip)) {
		nx_clip_close(p->clip);
		p->clip = NULL;
	}
	if (p->audio && !nx_audio_check(p->audio)) {
		nx_audio_close(p->audio);
		p->audio = NULL;
	}
	if (p->touch && !nx_touch_check(p->touch)) {
		nx_touch_close(p->touch);
		p->touch = NULL;
	}
	return TRUE;
}

void nx_channels_close(struct nx_peer *p)
{
	nx_clip_close(p->clip);
	nx_audio_close(p->audio);
	nx_mic_close(p->mic);
	nx_cam_close(p->cam);
	nx_touch_close(p->touch);
	p->clip = NULL;
	p->audio = NULL;
	p->mic = NULL;
	p->cam = NULL;
	p->touch = NULL;
}
