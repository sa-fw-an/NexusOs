/* nexus-rdp: Hyprland headless output management via hyprctl.
 * (Hyprland 0.57 uses a Lua config, so monitor rules go through `hyprctl eval hl.monitor{}`.) */
#include <spawn.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <sys/wait.h>
#include <stdio.h>
#include "outputs.h"

extern char **environ;

static int run(const char *const argv[])
{
	pid_t pid;
	int st = 0;
	if (posix_spawnp(&pid, argv[0], NULL, NULL, (char *const *)argv, environ) != 0)
		return -1;
	if (waitpid(pid, &st, 0) < 0)
		return -1;
	return WIFEXITED(st) ? WEXITSTATUS(st) : -1;
}

int nx_outputs_set_mode(const char *name, int w, int h, int refresh, double scale,
                        const char *position)
{
	char code[512];
	snprintf(code, sizeof(code),
	         "hl.monitor({output=\"%s\", mode=\"%dx%d@%d\", position=\"%s\", scale=%.3f})", name, w,
	         h, refresh, position ? position : "auto-right", scale);
	const char *argv[] = { "hyprctl", "-q", "eval", code, NULL };
	return run(argv);
}

int nx_outputs_create(const char *name, int w, int h, int refresh, double scale,
                      const char *position)
{
	const char *argv[] = { "hyprctl", "-q", "output", "create", "headless", name, NULL };
	/* Set the rule first so the output comes up at the right size */
	nx_outputs_set_mode(name, w, h, refresh, scale, position);
	/* No second hl.monitor here: every modeset on a fresh output makes Hyprland and the shell
	 * re-lay out its bar/wallpaper/dock; the caller re-applies only if the size is wrong. */
	return run(argv) != 0 ? -1 : 0;
}

int nx_outputs_remove(const char *name)
{
	const char *argv[] = { "hyprctl", "-q", "output", "remove", name, NULL };
	return run(argv);
}

int nx_outputs_focus(const char *name)
{
	char code[256];
	snprintf(code, sizeof(code), "hl.dispatch(hl.dsp.focus({monitor=\"%s\"}))", name);
	const char *argv[] = { "hyprctl", "-q", "eval", code, NULL };
	return run(argv);
}

/* minimal scan of `hyprctl -j monitors`: calls fn for each monitor object */
static void each_monitor(void (*fn)(void *ud, const char *name, double x, double w, double scale,
                                    bool dpms, bool disabled),
                         void *ud)
{
	FILE *f = popen("hyprctl -j monitors all 2>/dev/null", "r");
	if (!f)
		return;
	static char buf[65536];
	size_t n = fread(buf, 1, sizeof(buf) - 1, f);
	pclose(f);
	buf[n] = 0;
	char *p = buf;
	while ((p = strstr(p, "\"name\": \""))) {
		char name[64] = "";
		sscanf(p + 9, "%63[^\"]", name);
		/* nested workspace objects have "name" too; a monitor name is directly followed by
		 * its "description", and its fields run until the next monitor's "description" */
		char *desc = strstr(p, "\"description\"");
		char *nextname = strstr(p + 1, "\"name\": \"");
		if (!desc || (nextname && desc > nextname)) {
			p++;
			continue;
		}
		char *end = strstr(desc + 1, "\"description\"");
		double x = 0, w = 0, sc = 1;
		char *q;
		if ((q = strstr(p, "\"width\": ")) && (!end || q < end)) w = atof(q + 9);
		if ((q = strstr(p, "\"x\": ")) && (!end || q < end)) x = atof(q + 5);
		if ((q = strstr(p, "\"scale\": ")) && (!end || q < end)) sc = atof(q + 9);
		bool dpms = (q = strstr(p, "\"dpmsStatus\": ")) && (!end || q < end) && !strncmp(q + 14, "true", 4);
		bool dis = (q = strstr(p, "\"disabled\": ")) && (!end || q < end) && !strncmp(q + 12, "true", 4);
		fn(ud, name, x, w, sc > 0 ? sc : 1, dpms, dis);
		p++;
	}
}

static void base_cb(void *ud, const char *name, double x, double w, double sc, bool dpms, bool dis)
{
	int *bx = ud;
	/* skip only our own outputs: anything else (incl. another instance's RDP-N) is a neighbour */
	const char *pre = getenv("NX_OUTPUT_PREFIX");
	if (!pre || !*pre)
		pre = "RDP-";
	if (dis || !strncmp(name, pre, strlen(pre)))
		return;
	int r = (int)(x + w / sc + 0.5);
	if (r > *bx)
		*bx = r;
}

int nx_outputs_base_x(void)
{
	int bx = 0;
	each_monitor(base_cb, &bx);
	const char *pre = getenv("NX_OUTPUT_PREFIX");
	if (pre && *pre && strcmp(pre, "RDP-"))
		bx += 20000; /* test instances: far away from anything real, never overlapping */
	return bx;
}

static void internal_cb(void *ud, const char *name, double x, double w, double sc, bool dpms, bool dis)
{
	bool *on = ud;
	if (!strncmp(name, "eDP", 3) && dpms && !dis)
		*on = true;
}

bool nx_outputs_internal_active(void)
{
	bool on = false;
	each_monitor(internal_cb, &on);
	return on;
}

int nx_outputs_move_workspaces(const char *from, const char *to)
{
	char code[512];
	snprintf(code, sizeof(code),
	         "for _, w in ipairs(hl.get_workspaces()) do if w.monitor and w.monitor.name == \"%s\" "
	         "then hl.dispatch(hl.dsp.workspace.move_to_monitor({workspace = w.id, monitor = \"%s\"})) end end",
	         from, to);
	const char *argv[] = { "hyprctl", "-q", "eval", code, NULL };
	return run(argv);
}

/* global cursor position (logical px) straight from Hyprland's socket: ~0.2 ms, no fork */
bool nx_outputs_cursorpos(int *x, int *y)
{
	const char *rt = getenv("XDG_RUNTIME_DIR"), *sig = getenv("HYPRLAND_INSTANCE_SIGNATURE");
	if (!rt || !sig)
		return false;
	struct sockaddr_un a = { .sun_family = AF_UNIX };
	if (snprintf(a.sun_path, sizeof(a.sun_path), "%s/hypr/%s/.socket.sock", rt, sig) >= (int)sizeof(a.sun_path))
		return false;
	int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
	if (fd < 0)
		return false;
	char buf[256] = { 0 };
	bool ok = false;
	if (connect(fd, (struct sockaddr *)&a, sizeof(a)) == 0 && write(fd, "j/cursorpos", 11) == 11) {
		ssize_t n = read(fd, buf, sizeof(buf) - 1);
		const char *px = n > 0 ? strstr(buf, "\"x\":") : NULL, *py = n > 0 ? strstr(buf, "\"y\":") : NULL;
		if (px && py) {
			*x = atoi(px + 4);
			*y = atoi(py + 4);
			ok = true;
		}
	}
	close(fd);
	return ok;
}
