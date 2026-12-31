/* nexus-rdp: native RDP server for Hyprland (NexusOS) - entry point + event loop */
#include <errno.h>
#include <getopt.h>
#include <poll.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include <winpr/synch.h>
#include <winpr/ssl.h>
#include <winpr/wtsapi.h>
#include <freerdp/channels/channels.h>
#include "audio.h"
#include "camera.h"
#include "clip.h"
#include "encoder.h"
#include "input.h"
#include "peer.h"
#include "wl.h"
#include "outputs.h"
#include "session.h"

static volatile sig_atomic_t quit;
static volatile sig_atomic_t relayout, reload;
/* The idle loop sleeps without a time limit and winpr's wait goes on after an interrupted poll: a signal has to wake it
 * through its event, or a stop waits until systemd kills the program (write() is allowed in a signal handler). */
static volatile sig_atomic_t wake_fd = -1;
static void wake_loop(void)
{
	int e = errno;
	uint64_t one = 1;
	if (wake_fd >= 0 && write(wake_fd, &one, sizeof(one)) < 0) { /* already signalled */ }
	errno = e;
}
static void on_signal(int s) { quit = 1; wake_loop(); }
static void on_hup(int s) { reload = 1; wake_loop(); }
static void on_usr1(int s) { relayout = 1; wake_loop(); }

static void usage(void)
{
	fprintf(stderr,
	        "usage: nexus-rdpd [options]\n"
	        "  -b, --bind ADDR      listen address (default 0.0.0.0, LAN clients only)\n"
	        "  -p, --port N         port (default 3389)\n"
	        "  -f, --fps N          output refresh / max fps (default 60)\n"
	        "  -q, --qp N           H.264 QP, lower = better (default 22)\n"
	        "  -g, --grace SEC      keep virtual monitors after disconnect (default 900 = 15 min)\n"
	        "  -m, --max-mbps N     cap video bitrate (VBR); default constant quality\n"
	        "      --no-refine      no 4:4:4 refinement of still screen areas (sharp text)\n"
	        "      --focus          focus RDP-1 on connect\n"
	        "      --no-lid-mode    do not move workspaces off a switched-off internal panel\n"
	        "      --no-tls-pam     refuse TLS-only clients (NLA only)\n"
	        "      --settle SEC     no new virtual monitor before this uptime (default 120)\n"
	        "      --settle-load L  a 1-min load above L counts as busy (default: number of cores)\n"
	        "      --busy-max SEC   a client waits at most this long for a busy computer (default 45)\n"
	        "      --output-cooldown SEC  min gap between monitor removal and creation (default 60)\n"
	        "      --preauth SEC    drop connections not authenticated within SEC (default 30)\n"
	        "      --codec C        auto (default: progressive on LAN, H.264 on slow/far links) | progressive | avc\n"
	        "      --avc-full-range H.264 BT.709 full range (default, like gnome-remote-desktop)\n"
	        "      --native-cursor  send the cursor shape to the client (default: cursor in video)\n"
	        "runtime: edit $XDG_CONFIG_HOME/nexus-rdp/runtime.conf (codec=, cursor=video|native,\n"
	        "         avc_range=limited|full) and send SIGHUP\n"
	        "      --shm            disable zero-copy dmabuf capture\n"
	        "      --allow-wan      accept clients outside the LAN\n"
	        "      --no-clipboard / --no-audio / --no-mic / --no-camera\n"
	        "config dir: $XDG_CONFIG_HOME/nexus-rdp (tls.crt, tls.key, sam)\n"
	        "virtual monitors are Hyprland headless outputs named RDP-1 and RDP-2\n");
}

/* runtime.conf: key=value lines, overrides command line, re-read on SIGHUP */
static void load_runtime(struct nx_config *c)
{
	FILE *f = fopen(c->runtime_conf, "r");
	if (!f)
		return;
	char line[256], k[64], v[128];
	while (fgets(line, sizeof(line), f))
		if (sscanf(line, " %63[^=# ] = %127s", k, v) == 2) {
			if (!strcmp(k, "codec"))
			{
				c->codec_auto = !strcmp(v, "auto");
				if (!c->codec_auto)
					c->codec = !strcmp(v, "avc") ? NX_CODEC_AVC : NX_CODEC_PROGRESSIVE;
			}
			else if (!strcmp(k, "cursor"))
				c->paint_cursor = strcmp(v, "native") != 0;
			else if (!strcmp(k, "avc_range"))
				c->avc_full_range = !strcmp(v, "full");
			else if (!strcmp(k, "scroll"))
				c->scroll_invert = !strcmp(v, "invert");
			else if (!strcmp(k, "refine"))
				c->refine = strcmp(v, "off") != 0;
		}
	fclose(f);
}

static void config_paths(struct nx_config *c)
{
	const char *xdg = getenv("XDG_CONFIG_HOME");
	char dir[400];
	if (xdg && *xdg)
		snprintf(dir, sizeof(dir), "%s/nexus-rdp", xdg);
	else
		snprintf(dir, sizeof(dir), "%s/.config/nexus-rdp", getenv("HOME"));
	mkdir(dir, 0700);
	snprintf(c->cert, sizeof(c->cert), "%s/tls.crt", dir);
	snprintf(c->key, sizeof(c->key), "%s/tls.key", dir);
	snprintf(c->sam, sizeof(c->sam), "%s/sam", dir);
	if (access(c->cert, R_OK) || access(c->key, R_OK)) {
		char host[128] = "nexusos";
		gethostname(host, sizeof(host) - 1);
		char cmd[1600];
		snprintf(cmd, sizeof(cmd),
		         "umask 077; openssl req -x509 -newkey rsa:2048 -nodes -days 3650 "
		         "-subj '/CN=%s' -keyout '%s' -out '%s' >/dev/null 2>&1",
		         host, c->key, c->cert);
		NX_LOG("generating self-signed TLS certificate in %s", dir);
		if (system(cmd) != 0)
			NX_ERR("openssl failed");
	}
	struct stat st;
	c->nla = stat(c->sam, &st) == 0 && st.st_size > 0;
	if (c->nla && (st.st_mode & 077))
		NX_ERR("WARNING: %s is readable by others, chmod 600 it", c->sam);
}

int main(int argc, char **argv)
{
	struct nx_server srv = { .cfg = { .bind = "0.0.0.0", .port = 3389, .fps = 60, .qp = 22,
		                          .allow_tls_pam = true, .dmabuf = true, .lid_mode = true,
		                          .grace_sec = 900, .clipboard = true, .audio = true,
		                          .mic = true, .camera = true, .refine = true, .paint_cursor = true, .codec = NX_CODEC_PROGRESSIVE, .codec_auto = true, .avc_full_range = true,
		                          .settle_sec = 120, .settle_load = 0, .busy_max_sec = 45, .output_cooldown_sec = 60, .preauth_sec = 30 } };
	static const struct option opts[] = {
		{ "bind", 1, 0, 'b' },       { "port", 1, 0, 'p' },        { "fps", 1, 0, 'f' },
		{ "qp", 1, 0, 'q' },         { "grace", 1, 0, 'g' },       { "no-tls-pam", 0, 0, 1 },
		{ "native-cursor", 0, 0, 2 }, { "codec", 1, 0, 11 }, { "avc-full-range", 0, 0, 12 }, { "focus", 0, 0, 3 },         { "shm", 0, 0, 4 },
		{ "allow-wan", 0, 0, 5 },    { "no-lid-mode", 0, 0, 6 },   { "no-clipboard", 0, 0, 7 },
		{ "no-audio", 0, 0, 8 },     { "no-mic", 0, 0, 9 }, { "no-camera", 0, 0, 18 }, { "no-refine", 0, 0, 10 }, { "max-mbps", 1, 0, 'm' },        { "help", 0, 0, 'h' },
		{ "settle", 1, 0, 13 }, { "settle-load", 1, 0, 14 }, { "output-cooldown", 1, 0, 15 }, { "preauth", 1, 0, 16 }, { "busy-max", 1, 0, 17 },
		{ 0 },
	};
	int c;
	while ((c = getopt_long(argc, argv, "b:p:f:q:g:m:h", opts, NULL)) != -1) {
		switch (c) {
		case 'b': srv.cfg.bind = optarg; break;
		case 'p': srv.cfg.port = atoi(optarg); break;
		case 'f': srv.cfg.fps = atoi(optarg); break;
		case 'q': srv.cfg.qp = atoi(optarg); break;
		case 'g': srv.cfg.grace_sec = atoi(optarg); break;
		case 1: srv.cfg.allow_tls_pam = false; break;
		case 2: srv.cfg.paint_cursor = false; break;
		case 11:
			srv.cfg.codec_auto = !strcmp(optarg, "auto");
			srv.cfg.codec = !strcmp(optarg, "avc") ? NX_CODEC_AVC : NX_CODEC_PROGRESSIVE;
			break;
		case 12: srv.cfg.avc_full_range = true; break;
		case 3: srv.cfg.focus_output = true; break;
		case 4: srv.cfg.dmabuf = false; break;
		case 5: srv.cfg.allow_wan = true; break;
		case 6: srv.cfg.lid_mode = false; break;
		case 7: srv.cfg.clipboard = false; break;
		case 8: srv.cfg.audio = false; break;
		case 9: srv.cfg.mic = false; break;
		case 18: srv.cfg.camera = false; break;
		case 10: srv.cfg.refine = false; break;
		case 'm': srv.cfg.max_mbps = atoi(optarg); break;
		case 13: srv.cfg.settle_sec = atoi(optarg); break;
		case 14: srv.cfg.settle_load = atof(optarg); break;
		case 15: srv.cfg.output_cooldown_sec = atoi(optarg); break;
		case 16: srv.cfg.preauth_sec = atoi(optarg); break;
		case 17: srv.cfg.busy_max_sec = atoi(optarg); break;
		default: usage(); return c == 'h' ? 0 : 2;
		}
	}
	if (srv.cfg.settle_load <= 0)
		srv.cfg.settle_load = (double)sysconf(_SC_NPROCESSORS_ONLN);
	config_paths(&srv.cfg);
	nx_enc_set_max_mbps(srv.cfg.max_mbps);
	nx_enc_set_full_range(srv.cfg.avc_full_range);
	snprintf(srv.cfg.runtime_conf, sizeof(srv.cfg.runtime_conf), "%.*s/runtime.conf",
	         (int)(strrchr(srv.cfg.sam, '/') - srv.cfg.sam), srv.cfg.sam);
	load_runtime(&srv.cfg);
	nx_input_set_scroll_invert(srv.cfg.scroll_invert);
	NX_LOG("video: codec=%s cursor=%s avc_range=%s",
	       srv.cfg.codec_auto ? "auto" : srv.cfg.codec == NX_CODEC_AVC ? "avc" : "progressive",
	       srv.cfg.paint_cursor ? "video" : "native", srv.cfg.avc_full_range ? "full" : "limited");
	NX_LOG("security: NLA=%s (SAM %s), TLS+PAM=%s", srv.cfg.nla ? "on" : "off", srv.cfg.sam,
	       srv.cfg.allow_tls_pam ? "on" : "off");
	if (!srv.cfg.nla && !srv.cfg.allow_tls_pam) {
		NX_ERR("no authentication method enabled (run nexus-rdp-passwd)");
		return 1;
	}

	signal(SIGINT, on_signal);
	signal(SIGTERM, on_signal);
	signal(SIGPIPE, SIG_IGN);
	signal(SIGUSR1, on_usr1); /* dev: apply $NX_TEST_LAYOUT2 */
	signal(SIGHUP, on_hup);   /* re-read runtime.conf */

	winpr_InitializeSSL(WINPR_SSL_INIT_DEFAULT);
	WTSRegisterWtsApiFunctionTable(FreeRDP_InitWtsApi());

	if (!(srv.wl = nx_wl_connect()))
		return 1;
	HANDLE wlh = CreateFileDescriptorEventA(NULL, FALSE, FALSE, nx_wl_fd(srv.wl), WINPR_FD_READ);

	srv.wake = CreateEvent(NULL, TRUE, FALSE, NULL); /* winpr has no auto-reset events: reset below */
	wake_fd = GetEventFileDescriptor(srv.wake);
	if (srv.cfg.camera) {
		srv.wl->on_lock = nx_cam_set_locked;
		nx_cam_set_locked(srv.wl->locked);
		nx_cam_init();
	}
	nx_audio_cleanup(); /* a crashed run may have left its sink as the default output */

	srv.listener = freerdp_listener_new();
	srv.listener->info = &srv;
	srv.listener->PeerAccepted = nx_peer_accepted;
	if (!srv.listener->Open(srv.listener, srv.cfg.bind, (UINT16)srv.cfg.port)) {
		NX_ERR("cannot listen on %s:%d", srv.cfg.bind, srv.cfg.port);
		return 1;
	}
	NX_LOG("listening on %s:%d (fps cap %d, settle %d s / load %.2f, output cooldown %d s)", srv.cfg.bind,
	       srv.cfg.port, srv.cfg.fps, srv.cfg.settle_sec, srv.cfg.settle_load, srv.cfg.output_cooldown_sec);

	/* RDP-N left behind by a crashed run: a client adopts them on connect; if none comes within
	 * the grace period, remove them so an ownerless output doesn't stay up forever */
	char orphan[NX_MAX_MONS][16];
	int norphan = 0;
	for (int i = 0; i < NX_MAX_MONS; i++) {
		const char *pre = getenv("NX_OUTPUT_PREFIX");
		snprintf(orphan[norphan], sizeof(orphan[0]), "%s%d", pre && *pre ? pre : "RDP-", i + 1);
		if (nx_wl_wait_output(srv.wl, orphan[norphan], 0))
			NX_LOG("found leftover output %s: reuse on connect, else remove in %d s", orphan[norphan++],
			       srv.cfg.grace_sec);
	}
	srv.last_output_op_us = nx_output_op_load(); /* cooldown survives restarts */
	uint64_t orphan_at = norphan ? nx_now_us() + (uint64_t)srv.cfg.grace_sec * 1000000 : 0;

	int exit_code = 0, accept_fails = 0;
	while (!quit) {
		if (orphan_at && (srv.session || nx_now_us() >= orphan_at)) {
			for (int i = 0; i < norphan && !srv.session; i++)
				if (nx_wl_wait_output(srv.wl, orphan[i], 0)) {
					NX_LOG("removing leftover output %s", orphan[i]);
					nx_outputs_remove(orphan[i]);
					nx_output_op_mark(&srv);
				}
			orphan_at = 0; /* adopted by a session or removed */
		}
		HANDLE h[MAXIMUM_WAIT_OBJECTS];
		DWORD n = srv.listener->GetEventHandles(srv.listener, h, 16);
		h[n++] = wlh;
		h[n++] = srv.wake;
		HANDLE clip = nx_clip_wake_handle();
		if (clip)
			h[n++] = clip;
		for (int i = 0; i < srv.npeers; i++) {
			if (((struct nx_peer *)srv.peers[i]->context)->auth_thread)
				continue; /* its own thread reads the socket */
			DWORD k = nx_peer_handles(srv.peers[i], &h[n], MAXIMUM_WAIT_OBJECTS - n);
			if (k == 0) {
				nx_peer_close(srv.peers[i]);
				goto next;
			}
			n += k;
		}
		HANDLE pcm = nx_audio_pcm_handle();
		if (pcm)
			h[n++] = pcm;
		wl_display_dispatch_pending(srv.wl->dpy);
		wl_display_flush(srv.wl->dpy);
		/* Event-driven when idle: with no connection and no session the loop sleeps on the
		 * listening socket + the Wayland fd only (INFINITE). A session in its grace period only
		 * needs to wake for its removal deadline; leftover outputs for theirs. The 100 ms tick
		 * (pings, refinement, stats, pre-auth timeout) runs only while a client is connected. */
		DWORD timeout = INFINITE;
		uint64_t tnow = nx_now_us();
		if (srv.npeers)
			timeout = 100;
		else if (srv.session && srv.session->remove_at) {
			uint64_t at = srv.session->remove_at;
			if (srv.session->home_at && srv.session->home_at < at)
				at = srv.session->home_at;
			timeout = at > tnow ? (DWORD)((at - tnow) / 1000 + 1) : 0;
		}
		if (orphan_at) {
			DWORD t = orphan_at > tnow ? (DWORD)((orphan_at - tnow) / 1000 + 1) : 0;
			if (timeout == INFINITE || t < timeout)
				timeout = t;
		}
		if (WaitForMultipleObjects(n, h, FALSE, timeout) == WAIT_FAILED) {
			NX_ERR("wait failed");
			exit_code = 1;
			break;
		}
		(void)ResetEvent(srv.wake); /* before looking at what it announces */
		if (WaitForSingleObject(wlh, 0) == WAIT_OBJECT_0 && nx_wl_dispatch(srv.wl) < 0) {
			NX_ERR("lost Wayland connection");
			exit_code = 1;
			break;
		}
		/* one connection that could not be accepted (the caller was gone already, no memory for it) is no reason
		 * to end the session of the others */
		if (srv.listener->CheckFileDescriptor(srv.listener))
			accept_fails = 0;
		else if (++accept_fails < 50) {
			NX_ERR("cannot accept a connection");
			(void)poll(NULL, 0, 20);
		} else {
			NX_ERR("listener failure");
			exit_code = 1;
			break;
		}
		nx_peers_auth_tick(&srv);
		for (int i = 0; i < srv.npeers; i++)
			if (!((struct nx_peer *)srv.peers[i]->context)->auth_thread && !nx_peer_check(srv.peers[i])) {
				nx_peer_close(srv.peers[i]);
				break; /* array changed */
			}
		if (reload) {
			reload = 0;
			load_runtime(&srv.cfg);
			nx_enc_set_full_range(srv.cfg.avc_full_range);
			nx_input_set_scroll_invert(srv.cfg.scroll_invert);
			NX_LOG("runtime: scroll=%s refine=%s", srv.cfg.scroll_invert ? "invert" : "normal",
			       srv.cfg.refine ? "on" : "off");
			NX_LOG("runtime: codec=%s cursor=%s avc_range=%s",
			       srv.cfg.codec_auto ? "auto" : srv.cfg.codec == NX_CODEC_AVC ? "avc" : "progressive",
			       srv.cfg.paint_cursor ? "video" : "native", srv.cfg.avc_full_range ? "full" : "limited");
			if (srv.session)
				srv.session->reconfigure = true; /* its tick looks first whether the outputs still exist */
		}
		if (relayout && srv.session) {
			struct nx_layout l;
			relayout = 0;
			const char *spec = getenv("NX_TEST_LAYOUT2");
			if (spec && nx_layout_parse(spec, &l)) {
				NX_LOG("test: switching layout to %s", spec);
				nx_session_request_layout(srv.session, srv.session->owner, &l);
				setenv("NX_TEST_LAYOUT2", getenv("NX_TEST_LAYOUT") ? getenv("NX_TEST_LAYOUT") : spec, 1);
				if (getenv("NX_TEST_LAYOUT"))
					setenv("NX_TEST_LAYOUT", spec, 1);
			}
		}
		if (pcm && WaitForSingleObject(pcm, 0) == WAIT_OBJECT_0)
			nx_audio_pump();
		nx_clip_tick();
		nx_peers_wait_tick(&srv);
		nx_session_tick(&srv);
	next:;
	}
	NX_LOG("shutting down (virtual monitors are left for the next run; the unit's ExecStopPost removes them when the service is disabled)");
	while (srv.npeers)
		nx_peer_close(srv.peers[0]);
	nx_cam_exit();
	nx_session_destroy(&srv, false);
	srv.listener->Close(srv.listener);
	freerdp_listener_free(srv.listener);
	CloseHandle(wlh);
	nx_wl_free(srv.wl);
	return exit_code;
}
