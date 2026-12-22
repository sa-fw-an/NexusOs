/* nexus-rdp: uinput multitouch (type B protocol) */
#include <fcntl.h>
#include <linux/uinput.h>
#include <spawn.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <unistd.h>
#include "mt_uinput.h"

#define SLOTS 10
extern char **environ;

struct nx_mt {
	int fd, w, h;
	int ids[SLOTS]; /* RDP contact id per slot, -1 free */
	int tracking;
	int down;
};

static void emit(int fd, int type, int code, int val)
{
	struct input_event ev = { .type = (unsigned short)type, .code = (unsigned short)code, .value = val };
	(void)!write(fd, &ev, sizeof(ev));
}

struct nx_mt *nx_mt_new(int index, const char *output, int w, int h)
{
	int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK | O_CLOEXEC);
	if (fd < 0) {
		NX_LOG("touch: /dev/uinput not writable, using pointer emulation");
		return NULL;
	}
	ioctl(fd, UI_SET_EVBIT, EV_KEY);
	ioctl(fd, UI_SET_KEYBIT, BTN_TOUCH);
	ioctl(fd, UI_SET_EVBIT, EV_ABS);
	ioctl(fd, UI_SET_PROPBIT, INPUT_PROP_DIRECT);
	int axes[] = { ABS_X, ABS_Y, ABS_MT_SLOT, ABS_MT_TRACKING_ID, ABS_MT_POSITION_X, ABS_MT_POSITION_Y };
	for (size_t i = 0; i < sizeof(axes) / sizeof(axes[0]); i++) {
		ioctl(fd, UI_SET_ABSBIT, axes[i]);
		struct uinput_abs_setup a = { .code = (unsigned short)axes[i] };
		switch (axes[i]) {
		case ABS_X: case ABS_MT_POSITION_X: a.absinfo.maximum = w - 1; a.absinfo.resolution = 10; break;
		case ABS_Y: case ABS_MT_POSITION_Y: a.absinfo.maximum = h - 1; a.absinfo.resolution = 10; break;
		case ABS_MT_SLOT: a.absinfo.maximum = SLOTS - 1; break;
		case ABS_MT_TRACKING_ID: a.absinfo.maximum = 65535; break;
		}
		ioctl(fd, UI_ABS_SETUP, &a);
	}
	struct uinput_setup us = { .id = { BUS_VIRTUAL, 0x1d6b, 0x0105, 1 } };
	snprintf(us.name, sizeof(us.name), "nexus-rdp-touch-%d", index + 1);
	if (ioctl(fd, UI_DEV_SETUP, &us) < 0 || ioctl(fd, UI_DEV_CREATE) < 0) {
		close(fd);
		return NULL;
	}
	struct nx_mt *mt = calloc(1, sizeof(*mt));
	mt->fd = fd;
	mt->w = w;
	mt->h = h;
	for (int i = 0; i < SLOTS; i++)
		mt->ids[i] = -1;
	/* bind the touchscreen to its monitor */
	char code[256];
	snprintf(code, sizeof(code), "hl.device({name=\"%s\", output=\"%s\"})", us.name, output);
	const char *argv[] = { "hyprctl", "-q", "eval", code, NULL };
	pid_t pid;
	if (posix_spawnp(&pid, argv[0], NULL, NULL, (char *const *)argv, environ) == 0)
		waitpid(pid, NULL, 0);
	NX_LOG("touch: uinput touchscreen %s (%dx%d) -> %s", us.name, w, h, output);
	return mt;
}

int nx_mt_width(struct nx_mt *mt) { return mt->w; }
int nx_mt_height(struct nx_mt *mt) { return mt->h; }

void nx_mt_contact(struct nx_mt *mt, int id, int x, int y, int state)
{
	int slot = -1;
	for (int i = 0; i < SLOTS; i++)
		if (mt->ids[i] == id)
			slot = i;
	if (state == 0 && slot < 0)
		for (int i = 0; i < SLOTS && slot < 0; i++)
			if (mt->ids[i] < 0) {
				slot = i;
				mt->ids[i] = id;
				emit(mt->fd, EV_ABS, ABS_MT_SLOT, slot);
				emit(mt->fd, EV_ABS, ABS_MT_TRACKING_ID, mt->tracking++ & 0xffff);
				if (mt->down++ == 0)
					emit(mt->fd, EV_KEY, BTN_TOUCH, 1);
			}
	if (slot < 0)
		return;
	emit(mt->fd, EV_ABS, ABS_MT_SLOT, slot);
	if (state == 2) {
		emit(mt->fd, EV_ABS, ABS_MT_TRACKING_ID, -1);
		mt->ids[slot] = -1;
		if (--mt->down == 0)
			emit(mt->fd, EV_KEY, BTN_TOUCH, 0);
	} else {
		x = x < 0 ? 0 : x >= mt->w ? mt->w - 1 : x;
		y = y < 0 ? 0 : y >= mt->h ? mt->h - 1 : y;
		emit(mt->fd, EV_ABS, ABS_MT_POSITION_X, x);
		emit(mt->fd, EV_ABS, ABS_MT_POSITION_Y, y);
		emit(mt->fd, EV_ABS, ABS_X, x);
		emit(mt->fd, EV_ABS, ABS_Y, y);
	}
	emit(mt->fd, EV_SYN, SYN_REPORT, 0);
}

void nx_mt_free(struct nx_mt *mt)
{
	if (!mt)
		return;
	ioctl(mt->fd, UI_DEV_DESTROY);
	close(mt->fd);
	free(mt);
}
