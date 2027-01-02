/* nexus-rdp: Hyprland headless output management via hyprctl.
 * (Hyprland 0.57 uses a Lua config, so monitor rules go through `hyprctl eval hl.monitor{}`.) */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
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

/* hyprctl says "ok" or what is wrong, but leaves with 0 either way: read the answer, else a command that the
 * compositor does not know fails for ever without a trace */
static bool eval(const char *code)
{
	int fd[2], st;
	char out[512];
	size_t n = 0;
	ssize_t r;
	pid_t pid;
	posix_spawn_file_actions_t fa;
	const char *argv[] = { "hyprctl", "eval", code, NULL };
	if (pipe2(fd, O_CLOEXEC) < 0)
		return false;
	posix_spawn_file_actions_init(&fa);
	posix_spawn_file_actions_adddup2(&fa, fd[1], 1);
	int bad = posix_spawnp(&pid, argv[0], &fa, NULL, (char *const *)argv, environ);
	posix_spawn_file_actions_destroy(&fa);
	close(fd[1]);
	if (!bad) {
		while (n < sizeof(out) - 1 && ((r = read(fd[0], out + n, sizeof(out) - 1 - n)) > 0 || (r < 0 && errno == EINTR)))
			n += r > 0 ? (size_t)r : 0;
		waitpid(pid, &st, 0);
	}
	close(fd[0]);
	out[n] = 0;
	if (bad || strncmp(out, "ok", 2)) {
		NX_ERR("the compositor refused a command: %s", bad ? strerror(bad) : out);
		return false;
	}
	return true;
}

int nx_outputs_set_mode(const char *name, int w, int h, int refresh, double scale,
                        const char *position)
{
	char code[512];
	snprintf(code, sizeof(code),
	         "hl.monitor({output=\"%s\", mode=\"%dx%d@%d\", position=\"%s\", scale=%.3f})", name, w,
	         h, refresh, position ? position : "auto-right", scale);
	return eval(code) ? 0 : -1;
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
	return eval(code) ? 0 : -1;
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
		return bx + 20000; /* test instances: far away from anything real, never overlapping */
	/* not beside the last real display: one connected later would end up behind ours, and the pointer
	 * would have to cross a screen nobody sees. Hyprland does not let it out into the empty space. */
	return bx + 10000;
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

/* Moving workspaces between screens. take: every workspace with windows on screens called p...; give: moves them;
 * show: what was on the screen is on the screen again. While locked, the NexusOS lock screen has desktop
 * 2147483647 - N in front of N and goes back to N by that number (Lock.qml), so there that one is shown. */
#define LOCKED_FROM "2147483647"
static const char workspaces_lua[] =
	"local function lock(id) return id > 1000000 end "
	"local function front(m) local a = m and m.active_workspace local id = a and a.id or 0 "
	"if lock(id) then return " LOCKED_FROM " - id end return id end "
	"local function sel(w) return w.id > 0 and w.id or \"name:\" .. w.name end "
	"local function move(w, to) hl.dispatch(hl.dsp.workspace.move({ workspace = w, monitor = to })) end "
	"local function take(p) local t = {} for _, w in ipairs(hl.get_workspaces()) do local m = w.monitor "
	"if m and m.name:sub(1, #p) == p and not w.special and not lock(w.id) and (w.windows or 1) > 0 then "
	"t[#t + 1] = { sel(w), m.name, w.id == front(m), w.id } end end return t end "
	"local function show(e, to) local m = hl.get_monitor(to) if not m then return end "
	"hl.dispatch(hl.dsp.focus({ monitor = to })) local a = m.active_workspace "
	"if a and lock(a.id) and e[4] > 0 then local k = " LOCKED_FROM " - e[4] "
	"if hl.get_workspace(k) then move(k, to) end hl.dispatch(hl.dsp.focus({ workspace = k })) "
	"else hl.dispatch(hl.dsp.focus({ workspace = e[1] })) end end "
	/* bring: what the screen shows stays there, unless that is an empty desktop */
	"local function bring(t, to) local m = hl.get_monitor(to) if not m then return end "
	"local n = front(m) local w = n > 0 and hl.get_workspace(n) local empty = not w or w.windows == 0 "
	"for _, e in ipairs(t) do move(e[1], to) end "
	"for _, e in ipairs(t) do if e[3] and empty then show(e, to) empty = false end end end ";

int nx_outputs_move_workspaces(const char *from, const char *to)
{
	char code[3072];
	snprintf(code, sizeof(code),
	         "%s bring(take(\"%s\"), \"%s\")", workspaces_lua, from, to);
	return eval(code) ? 0 : -1;
}

static const char *own_prefix(void)
{
	const char *pre = getenv("NX_OUTPUT_PREFIX");
	return pre && *pre ? pre : "RDP-";
}

static void home_cb(void *ud, const char *name, double x, double w, double sc, bool dpms, bool dis)
{
	char *home = ud;
	/* the built-in panel first, else the first screen that is on */
	if (dis || !dpms || !strncmp(name, own_prefix(), strlen(own_prefix())))
		return;
	if (!*home || (!strncmp(name, "eDP", 3) && strncmp(home, "eDP", 3)))
		snprintf(home, 64, "%s", name);
}

static bool home_screen(char home[64])
{
	home[0] = 0;
	each_monitor(home_cb, home);
	return home[0] != 0;
}

bool nx_outputs_focus_home(void)
{
	char home[64];
	if (!home_screen(home))
		return false;
	nx_outputs_focus(home);
	return true;
}

/* The compositor's Lua state remembers which workspace came from which of our screens, so the way back also works
 * after this server was restarted. */
bool nx_outputs_windows_home(void)
{
	char home[64], code[3072];
	if (!home_screen(home))
		return false;
	snprintf(code, sizeof(code),
	         "%s nexus_rdp_home = take(\"%s\") bring(nexus_rdp_home, \"%s\")",
	         workspaces_lua, own_prefix(), home);
	NX_LOG("windows of the remote screens go to %s until a client returns", home);
	eval(code);
	return true;
}

void nx_outputs_windows_back(const char *first)
{
	char code[3072];
	snprintf(code, sizeof(code),
	         "%s local t = nexus_rdp_home or {} nexus_rdp_home = nil "
	         "local rest = {} for _, e in ipairs(t) do if not hl.get_workspace(e[1]) then e[3] = false "
	         "elseif hl.get_monitor(e[2]) then move(e[1], e[2]) else rest[#rest + 1] = { e[1], e[2], e[3], e[4] } e[3] = false end end "
	         "for _, e in ipairs(t) do if e[3] then show(e, e[2]) end end bring(rest, \"%s\")",
	         workspaces_lua, first); /* fewer screens than before: the rest comes to the first */
	eval(code);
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
