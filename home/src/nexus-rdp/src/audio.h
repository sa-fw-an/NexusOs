/* nexus-rdp: audio playback (RDPSND) and microphone (AUDIN) via PipeWire */
#pragma once
void nx_audio_cleanup(void); /* at start: remove what a crashed run left in the sound server */
#include <winpr/wtypes.h>
struct nx_peer;
struct nx_audio;
struct nx_mic;
struct nx_audio *nx_audio_open(struct nx_peer *p); /* static rdpsnd channel */
HANDLE nx_audio_handle(struct nx_audio *a);        /* rdpsnd messages */
HANDLE nx_audio_pcm_handle(void);                  /* captured PCM ready (shared) */
BOOL nx_audio_check(struct nx_audio *a);
void nx_audio_pump(void); /* send captured PCM to every peer */
void nx_audio_close(struct nx_audio *a);

struct nx_mic *nx_mic_open(struct nx_peer *p); /* dynamic audin channel */
void nx_mic_close(struct nx_mic *m);
