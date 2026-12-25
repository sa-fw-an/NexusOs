/* nexus-rdp: input injection via zwlr_virtual_pointer_v1 + zwp_virtual_keyboard_v1.
 * The pointer is bound to the RDP output, so absolute coordinates map 1:1. */
#define _GNU_SOURCE
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <linux/input-event-codes.h>
#include <xkbcommon/xkbcommon.h>
#include <freerdp/input.h>
#include "input.h"
#include "wl.h"
#include "wlr-virtual-pointer-unstable-v1-client-protocol.h"
#include "virtual-keyboard-unstable-v1-client-protocol.h"

struct nx_ptr {
	struct nx_output *out;
	struct zwlr_virtual_pointer_v1 *ptr;
	struct nx_rect r; /* desktop rect */
};

struct nx_input {
	struct nx_wl *wl;
	struct nx_ptr ptrs[NX_INPUT_MAX_OUT];
	int nptrs;
	struct zwlr_virtual_pointer_v1 *ptr; /* pointer of the monitor under the mouse */
	struct zwp_virtual_keyboard_v1 *kbd;
	char layout[32], variant[32];
	struct xkb_context *xkb;
	struct xkb_keymap *keymap;
	struct xkb_state *state;
	uint32_t mods[4]; /* depressed latched locked group last sent */
	int w, h; /* size of the current pointer's monitor */
	int ox, oy; /* its desktop origin */
	int last_x, last_y;
	/* touch emulation */
	int touch_n, touch_id0, t_last_y, t_last_x;
	bool skip_next_numlock; /* Pause arrives as E1 1D + 45 */
	uint8_t keys_down[256];
	uint16_t utf16_high; /* first half of a surrogate pair */
	uint32_t key_at; /* time of the last key event from the client, repeats included */
	uint8_t btn_down[8];
};

static bool g_scroll_invert;
void nx_input_set_scroll_invert(bool invert) { g_scroll_invert = invert; }

static uint32_t ms_now(void) { return (uint32_t)(nx_now_us() / 1000); }
static void axis_source(struct nx_input *in, uint32_t source);
static void ptr_button(struct nx_input *in, int idx, uint32_t btn, bool down);
static void ptr_move(struct nx_input *in, int x, int y);

void nx_input_layout_from_lcid(uint32_t lcid, const char **layout, const char **variant)
{
	static const struct { uint32_t id; const char *l, *v; } map[] = {
		{ 0x00000409, "us", "" },      { 0x00020409, "us", "intl" }, { 0x00010409, "us", "dvorak" },
		{ 0x00000809, "gb", "" },      { 0x00001809, "ie", "" },     { 0x00000407, "de", "" },
		{ 0x00000807, "ch", "" },      { 0x0000100c, "ch", "fr" },   { 0x0000040c, "fr", "" },
		{ 0x0000080c, "be", "" },      { 0x00000c0c, "ca", "" },     { 0x00001009, "ca", "eng" },
		{ 0x00000410, "it", "" },      { 0x0000040a, "es", "" },     { 0x0000080a, "latam", "" },
		{ 0x00000816, "pt", "" },      { 0x00000416, "br", "" },     { 0x00000413, "nl", "" },
		{ 0x00000406, "dk", "" },      { 0x00000414, "no", "" },     { 0x0000041d, "se", "" },
		{ 0x0000040b, "fi", "" },      { 0x00000405, "cz", "" },     { 0x00000415, "pl", "" },
		{ 0x0000040e, "hu", "" },      { 0x00000419, "ru", "" },     { 0x00000422, "ua", "" },
		{ 0x0000041f, "tr", "" },      { 0x00000408, "gr", "" },     { 0x00000411, "jp", "" },
		{ 0x00000412, "kr", "" },      { 0x00000445, "bd", "" },     { 0x00000439, "in", "" },
		{ 0x00000401, "ara", "" },     { 0x0000040d, "il", "" },
	};
	*layout = "us";
	*variant = "";
	for (size_t i = 0; i < sizeof(map) / sizeof(map[0]); i++)
		if (map[i].id == lcid) {
			*layout = map[i].l;
			*variant = map[i].v;
			return;
		}
	for (size_t i = 0; i < sizeof(map) / sizeof(map[0]); i++) /* language part only */
		if ((map[i].id & 0xffff) == (lcid & 0xffff) && (map[i].id >> 16) == 0) {
			*layout = map[i].l;
			*variant = map[i].v;
			return;
		}
	for (size_t i = 0; i < sizeof(map) / sizeof(map[0]); i++) /* same language, other country: Austria types German */
		if (lcid && (map[i].id & 0x3ff) == (lcid & 0x3ff) && (map[i].id >> 16) == 0) {
			*layout = map[i].l;
			*variant = map[i].v;
			return;
		}
}

/* RDP (PC set-1) scancode -> evdev keycode */
static int scancode_to_evdev(uint8_t code, bool ext)
{
	if (!ext) {
		if (code >= 0x01 && code <= 0x53)
			return code; /* identical for the main block */
		switch (code) {
		case 0x54: return KEY_SYSRQ;
		case 0x56: return KEY_102ND;
		case 0x57: return KEY_F11;
		case 0x58: return KEY_F12;
		case 0x59: return KEY_KPEQUAL;
		case 0x64: return KEY_F13; case 0x65: return KEY_F14; case 0x66: return KEY_F15;
		case 0x67: return KEY_F16; case 0x68: return KEY_F17; case 0x69: return KEY_F18;
		case 0x6a: return KEY_F19; case 0x6b: return KEY_F20; case 0x6c: return KEY_F21;
		case 0x6d: return KEY_F22; case 0x6e: return KEY_F23; case 0x76: return KEY_F24;
		case 0x70: return KEY_KATAKANAHIRAGANA;
		case 0x73: return KEY_RO;
		case 0x79: return KEY_HENKAN;
		case 0x7b: return KEY_MUHENKAN;
		case 0x7d: return KEY_YEN;
		case 0xf1: return KEY_HANJA;
		case 0xf2: return KEY_HANGEUL;
		}
		return 0;
	}
	switch (code) {
	case 0x1c: return KEY_KPENTER;
	case 0x1d: return KEY_RIGHTCTRL;
	case 0x35: return KEY_KPSLASH;
	case 0x37: return KEY_SYSRQ;
	case 0x38: return KEY_RIGHTALT;
	case 0x46: return KEY_PAUSE;
	case 0x47: return KEY_HOME;
	case 0x48: return KEY_UP;
	case 0x49: return KEY_PAGEUP;
	case 0x4b: return KEY_LEFT;
	case 0x4d: return KEY_RIGHT;
	case 0x4f: return KEY_END;
	case 0x50: return KEY_DOWN;
	case 0x51: return KEY_PAGEDOWN;
	case 0x52: return KEY_INSERT;
	case 0x53: return KEY_DELETE;
	case 0x5b: return KEY_LEFTMETA;
	case 0x5c: return KEY_RIGHTMETA;
	case 0x5d: return KEY_COMPOSE;
	case 0x5e: return KEY_POWER;
	case 0x5f: return KEY_SLEEP;
	case 0x63: return KEY_WAKEUP;
	case 0x10: return KEY_PREVIOUSSONG;
	case 0x19: return KEY_NEXTSONG;
	case 0x20: return KEY_MUTE;
	case 0x21: return KEY_CALC;
	case 0x22: return KEY_PLAYPAUSE;
	case 0x24: return KEY_STOPCD;
	case 0x2e: return KEY_VOLUMEDOWN;
	case 0x30: return KEY_VOLUMEUP;
	case 0x32: return KEY_HOMEPAGE;
	case 0x65: return KEY_SEARCH;
	case 0x66: return KEY_BOOKMARKS;
	case 0x67: return KEY_REFRESH;
	case 0x68: return KEY_STOP;
	case 0x69: return KEY_FORWARD;
	case 0x6a: return KEY_BACK;
	case 0x6c: return KEY_MAIL;
	case 0x6d: return KEY_MEDIA;
	}
	return 0;
}

static bool upload_keymap(struct nx_input *in)
{
	char *str = xkb_keymap_get_as_string(in->keymap, XKB_KEYMAP_FORMAT_TEXT_V1);
	if (!str)
		return false;
	size_t size = strlen(str) + 1;
	int fd = memfd_create("nexus-rdp-keymap", MFD_CLOEXEC);
	bool ok = fd >= 0 && write(fd, str, size) == (ssize_t)size;
	if (ok)
		zwp_virtual_keyboard_v1_keymap(in->kbd, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, fd, (uint32_t)size);
	if (fd >= 0)
		close(fd);
	free(str);
	return ok;
}

static bool build_keymap(struct nx_input *in, const char *layout, const char *variant)
{
	struct xkb_rule_names names = { .rules = "evdev", .model = "pc105", .layout = layout,
		                        .variant = variant, .options = NULL };
	struct xkb_keymap *km = xkb_keymap_new_from_names(in->xkb, &names, XKB_KEYMAP_COMPILE_NO_FLAGS);
	if (!km) {
		NX_ERR("xkb layout %s(%s) failed, using us", layout, variant);
		names.layout = layout = "us";
		names.variant = variant = "";
		km = xkb_keymap_new_from_names(in->xkb, &names, XKB_KEYMAP_COMPILE_NO_FLAGS);
		if (!km)
			return false;
	}
	if (in->state)
		xkb_state_unref(in->state);
	if (in->keymap)
		xkb_keymap_unref(in->keymap);
	in->keymap = km;
	in->state = xkb_state_new(km);
	memset(in->mods, 0xff, sizeof(in->mods));
	snprintf(in->layout, sizeof(in->layout), "%s", layout);
	snprintf(in->variant, sizeof(in->variant), "%s", variant);
	upload_keymap(in);
	/* a new keymap starts with a fresh xkb state: tell the compositor so (no stale depressed mods) */
	zwp_virtual_keyboard_v1_modifiers(in->kbd, 0, 0, 0, 0);
	memset(in->mods, 0, sizeof(in->mods));
	NX_LOG("input: keyboard layout=%s variant=%s", layout, variant);
	return true;
}

struct nx_input *nx_input_new(struct nx_wl *wl, const char *layout, const char *variant)
{
	struct nx_input *in = calloc(1, sizeof(*in));
	in->wl = wl;
	in->kbd = zwp_virtual_keyboard_manager_v1_create_virtual_keyboard(wl->vkbd_mgr, wl->seat);
	in->xkb = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
	build_keymap(in, layout, variant);
	/* start clean: build_keymap already sent modifiers(0, 0, 0, 0) before any key */
	wl_display_flush(wl->dpy);
	return in;
}

void nx_input_set_layout(struct nx_input *in, const char *layout, const char *variant)
{
	if (strcmp(in->layout, layout) || strcmp(in->variant, variant)) {
		nx_input_release_all(in, "keyboard layout change");
		build_keymap(in, layout, variant);
		wl_display_flush(in->wl->dpy);
	}
}

static void select_ptr(struct nx_input *in, int i)
{
	in->ptr = in->ptrs[i].ptr;
	in->w = in->ptrs[i].r.w;
	in->h = in->ptrs[i].r.h;
	in->ox = in->ptrs[i].r.x;
	in->oy = in->ptrs[i].r.y;
}

void nx_input_set_outputs(struct nx_input *in, int n, struct nx_output *const *outs,
                          const struct nx_rect *rects)
{
	struct nx_ptr old[NX_INPUT_MAX_OUT];
	int nold = in->nptrs;
	memcpy(old, in->ptrs, sizeof(old));
	in->nptrs = 0;
	in->ptr = NULL;
	for (int i = 0; i < n && i < NX_INPUT_MAX_OUT; i++) {
		struct nx_ptr np = { .out = outs[i], .r = rects[i] };
		for (int j = 0; j < nold; j++)
			if (old[j].ptr && old[j].out == outs[i]) {
				np.ptr = old[j].ptr;
				old[j].ptr = NULL;
			}
		if (!np.ptr) {
			if (in->wl->vptr_ver >= 2)
				np.ptr = zwlr_virtual_pointer_manager_v1_create_virtual_pointer_with_output(
				    in->wl->vptr_mgr, in->wl->seat, outs[i]->wl);
			else
				np.ptr = zwlr_virtual_pointer_manager_v1_create_virtual_pointer(in->wl->vptr_mgr,
				                                                                in->wl->seat);
		}
		in->ptrs[in->nptrs++] = np;
	}
	for (int j = 0; j < nold; j++)
		if (old[j].ptr)
			zwlr_virtual_pointer_v1_destroy(old[j].ptr);
	if (in->nptrs)
		select_ptr(in, 0);
	wl_display_flush(in->wl->dpy);
}

static void send_mods(struct nx_input *in)
{
	uint32_t m[4] = {
		xkb_state_serialize_mods(in->state, XKB_STATE_MODS_DEPRESSED),
		xkb_state_serialize_mods(in->state, XKB_STATE_MODS_LATCHED),
		xkb_state_serialize_mods(in->state, XKB_STATE_MODS_LOCKED),
		xkb_state_serialize_layout(in->state, XKB_STATE_LAYOUT_EFFECTIVE),
	};
	if (memcmp(m, in->mods, sizeof(m))) {
		memcpy(in->mods, m, sizeof(m));
		zwp_virtual_keyboard_v1_modifiers(in->kbd, m[0], m[1], m[2], m[3]);
	}
}

static void key_evdev(struct nx_input *in, int key, bool down)
{
	if (key <= 0 || key > 255)
		return;
	if (!down && !in->keys_down[key])
		return;
	bool repeat = down && in->keys_down[key];
	/* The client repeats a held key as more presses, with one release at the end. xkb counts presses, so
	 * passing repeats on left SUPER (or Shift, Ctrl, Alt) on after the release. */
	if (repeat && (key == KEY_LEFTMETA || key == KEY_RIGHTMETA || key == KEY_LEFTSHIFT || key == KEY_RIGHTSHIFT ||
	               key == KEY_LEFTCTRL || key == KEY_RIGHTCTRL || key == KEY_LEFTALT || key == KEY_RIGHTALT))
		return;
	in->keys_down[key] = down;
	zwp_virtual_keyboard_v1_key(in->kbd, ms_now(), (uint32_t)key,
	                            down ? WL_KEYBOARD_KEY_STATE_PRESSED : WL_KEYBOARD_KEY_STATE_RELEASED);
	if (!repeat)
		xkb_state_update_key(in->state, (xkb_keycode_t)key + 8, down ? XKB_KEY_DOWN : XKB_KEY_UP);
	send_mods(in);
}

/* Send the modifier state even if it looks unchanged. Hyprland keeps a virtual keyboard's
 * depressed/latched/locked mods exactly as the client last sent them (key events never update
 * them: devices/VirtualKeyboard.cpp, and it ORs them into every key from every keyboard:
 * InputManager::onKeyboardMod/shareModsFromAllKBs), so an explicit modifiers request is the only
 * way to clear a stuck one. */
static void force_mods(struct nx_input *in)
{
	memset(in->mods, 0xff, sizeof(in->mods));
	send_mods(in);
}

/* Release every key we hold and reset the modifier state to "locks only".
 * caps/num: -1 keep the current lock, 0/1 set it (from the client's TS_SYNC_EVENT).
 * Same reset Hyprland itself does for its keyboards (IKeyboard: updateModifiers(0, 0, locked,
 * group) "to avoid mods getting stuck"); key bookkeeping as gnome-remote-desktop
 * (grd-session-rdp.c pressed_keys, released on Synchronize and on session teardown).
 * Returns the number of keys that were still held. */
static int reset_keys(struct nx_input *in, int caps, int num)
{
	int n = 0;
	for (int k = 0; k < 256; k++)
		if (in->keys_down[k]) {
			in->keys_down[k] = 0;
			zwp_virtual_keyboard_v1_key(in->kbd, ms_now(), (uint32_t)k, WL_KEYBOARD_KEY_STATE_RELEASED);
			n++;
		}
	xkb_mod_mask_t locked = xkb_state_serialize_mods(in->state, XKB_STATE_MODS_LOCKED);
	xkb_layout_index_t group = xkb_state_serialize_layout(in->state, XKB_STATE_LAYOUT_EFFECTIVE);
	xkb_mod_index_t ci = xkb_keymap_mod_get_index(in->keymap, XKB_MOD_NAME_CAPS);
	xkb_mod_index_t ni = xkb_keymap_mod_get_index(in->keymap, XKB_MOD_NAME_NUM);
	if (caps >= 0 && ci != XKB_MOD_INVALID)
		locked = caps ? locked | (1u << ci) : locked & ~(1u << ci);
	if (num >= 0 && ni != XKB_MOD_INVALID)
		locked = num ? locked | (1u << ni) : locked & ~(1u << ni);
	/* a fresh state: nothing depressed or latched, whatever xkb thought was held */
	struct xkb_state *st = xkb_state_new(in->keymap);
	if (st) {
		xkb_state_unref(in->state);
		in->state = st;
		xkb_state_update_mask(in->state, 0, 0, locked, 0, 0, group);
	}
	force_mods(in);
	return n;
}

/* A client that loses the focus while the Windows key is down never sends its release, and it synchronizes
 * only when it gets the focus back. Windows still sends it the wheel meanwhile (it scrolls the window under the
 * pointer), so scrolling would be SUPER + wheel: switch desktops. A key that is really held keeps repeating. */
#define META_STALE_MS 1500
static void drop_stale_meta(struct nx_input *in)
{
	static const int meta[2] = { KEY_LEFTMETA, KEY_RIGHTMETA };
	uint32_t t = ms_now();
	if ((!in->keys_down[meta[0]] && !in->keys_down[meta[1]]) || t - in->key_at < META_STALE_MS)
		return;
	NX_LOG("input: Windows key held without a sign of life for %u ms: released before scrolling", t - in->key_at);
	/* SUPER pressed and released alone is a tap and opens the launcher: an unused key in between prevents that
	 * (AutoHotkey's "menu mask key") */
	key_evdev(in, KEY_F24, true);
	key_evdev(in, KEY_F24, false);
	for (int i = 0; i < 2; i++)
		key_evdev(in, meta[i], false);
}

void nx_input_key(struct nx_input *in, uint16_t flags, uint8_t code)
{
	in->key_at = ms_now();
	bool down = !(flags & KBD_FLAGS_RELEASE);
	int key;
	if (flags & KBD_FLAGS_EXTENDED1) { /* Pause/Break: E1 1D 45 */
		key = KEY_PAUSE;
		in->skip_next_numlock = true;
	} else if (!(flags & KBD_FLAGS_EXTENDED) && code == 0x45 && in->skip_next_numlock) {
		in->skip_next_numlock = down; /* swallow the 45 make+break that follows */
		return;
	} else
		key = scancode_to_evdev(code, flags & KBD_FLAGS_EXTENDED);
	if (!key) {
		NX_LOG("unmapped scancode 0x%02x ext=%d", code, !!(flags & KBD_FLAGS_EXTENDED));
		return;
	}
	/* Ctrl+Alt+F1..F12 from a virtual keyboard switches the computer's VT (Hyprland honours
	 * XF86Switch_VT_n): the session goes inactive, capture freezes and the remote user has no
	 * way back. Never forward it.
	 * A release still goes through: the F key may have been pressed before Ctrl+Alt. */
	bool fkey = (key >= KEY_F1 && key <= KEY_F10) || key == KEY_F11 || key == KEY_F12;
	if (down && fkey && (in->keys_down[KEY_LEFTCTRL] || in->keys_down[KEY_RIGHTCTRL]) &&
	    (in->keys_down[KEY_LEFTALT] || in->keys_down[KEY_RIGHTALT])) {
		NX_LOG("input: blocked Ctrl+Alt+F%d (would switch the virtual terminal)",
		       key <= KEY_F10 ? key - KEY_F1 + 1 : key == KEY_F11 ? 11 : 12);
		return;
	}
	key_evdev(in, key, down);
	wl_display_flush(in->wl->dpy);
}

/* find a keycode/level producing `sym` in the active layout */
static bool find_sym(struct nx_input *in, xkb_keysym_t sym, xkb_keycode_t *kc, bool *shift)
{
	xkb_layout_index_t lay = xkb_state_serialize_layout(in->state, XKB_STATE_LAYOUT_EFFECTIVE);
	xkb_keycode_t min = xkb_keymap_min_keycode(in->keymap), max = xkb_keymap_max_keycode(in->keymap);
	for (xkb_keycode_t k = min; k <= max && k < 264; k++)
		for (xkb_level_index_t lv = 0; lv < 2; lv++) {
			const xkb_keysym_t *syms;
			int n = xkb_keymap_key_get_syms_by_level(in->keymap, k, lay, lv, &syms);
			if (n == 1 && syms[0] == sym) {
				*kc = k;
				*shift = lv == 1;
				return true;
			}
		}
	return false;
}

void nx_input_unicode(struct nx_input *in, uint16_t flags, uint16_t unit)
{
	if (flags & KBD_FLAGS_RELEASE)
		return; /* we type the whole character on press */
	/* UTF-16: an emoji arrives as two events */
	uint32_t cp = unit;
	if (unit >= 0xd800 && unit < 0xdc00) {
		in->utf16_high = unit;
		return;
	}
	if (unit >= 0xdc00 && unit < 0xe000) {
		if (!in->utf16_high)
			return;
		cp = 0x10000 + ((uint32_t)(in->utf16_high - 0xd800) << 10) + (unit - 0xdc00u);
	}
	in->utf16_high = 0;
	if (cp == '\n')
		cp = '\r'; /* phones send a line feed; the key is Return */
	xkb_keysym_t sym = xkb_utf32_to_keysym(cp);
	if (sym == XKB_KEY_NoSymbol)
		return;
	xkb_keycode_t kc;
	bool shift;
	if (find_sym(in, sym, &kc, &shift)) {
		bool had_shift = in->keys_down[KEY_LEFTSHIFT];
		if (shift && !had_shift)
			key_evdev(in, KEY_LEFTSHIFT, true);
		if (!shift && had_shift)
			key_evdev(in, KEY_LEFTSHIFT, false);
		key_evdev(in, (int)kc - 8, true);
		key_evdev(in, (int)kc - 8, false);
		if (shift && !had_shift)
			key_evdev(in, KEY_LEFTSHIFT, false);
		if (!shift && had_shift)
			key_evdev(in, KEY_LEFTSHIFT, true);
		wl_display_flush(in->wl->dpy);
		return;
	}
	/* not in the layout: one-key temporary keymap (the wtype technique) */
	char name[64], km[1024];
	xkb_keysym_get_name(sym, name, sizeof(name));
	int len = snprintf(km, sizeof(km),
	                   "xkb_keymap {\n"
	                   "xkb_keycodes \"nx\" { minimum = 8; maximum = 255; <K1> = 9; };\n"
	                   "xkb_types \"nx\" { include \"complete\" };\n"
	                   "xkb_compatibility \"nx\" { include \"complete\" };\n"
	                   "xkb_symbols \"nx\" { key <K1> { [ %s ] }; };\n"
	                   "};\n",
	                   name);
	int fd = memfd_create("nexus-rdp-ukeymap", MFD_CLOEXEC);
	if (fd < 0 || write(fd, km, (size_t)len + 1) != len + 1) {
		if (fd >= 0)
			close(fd);
		return;
	}
	zwp_virtual_keyboard_v1_keymap(in->kbd, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, fd, (uint32_t)len + 1);
	close(fd);
	zwp_virtual_keyboard_v1_modifiers(in->kbd, 0, 0, 0, 0);
	zwp_virtual_keyboard_v1_key(in->kbd, ms_now(), 1, WL_KEYBOARD_KEY_STATE_PRESSED);
	zwp_virtual_keyboard_v1_key(in->kbd, ms_now(), 1, WL_KEYBOARD_KEY_STATE_RELEASED);
	upload_keymap(in); /* restore the real layout */
	force_mods(in);    /* and the real modifier state on it */
	wl_display_flush(in->wl->dpy);
	send_mods(in);
	wl_display_flush(in->wl->dpy);
}

void nx_input_rel(struct nx_input *in, int dx, int dy)
{
	if (!in->ptr)
		return;
	zwlr_virtual_pointer_v1_motion(in->ptr, ms_now(), wl_fixed_from_int(dx), wl_fixed_from_int(dy));
	zwlr_virtual_pointer_v1_frame(in->ptr);
	wl_display_flush(in->wl->dpy);
}

void nx_input_touch(struct nx_input *in, int id, int x, int y, int state)
{
	/* RDPEI -> pointer emulation: 1 finger = move/left button, 2 fingers = scroll */
	if (state == 0) {
		in->touch_n++;
		if (in->touch_n == 1) {
			in->touch_id0 = id;
			ptr_move(in, x, y);
			ptr_button(in, 0, BTN_LEFT, true);
		} else if (in->touch_n == 2) {
			ptr_button(in, 0, BTN_LEFT, false); /* becomes a scroll gesture */
			in->t_last_x = x;
			in->t_last_y = y;
		}
	} else if (state == 1) {
		if (in->touch_n == 1 && id == in->touch_id0)
			ptr_move(in, x, y);
		else if (in->touch_n >= 2 && id != in->touch_id0 && in->ptr) {
			int dy = y - in->t_last_y, dx = x - in->t_last_x;
			in->t_last_x = x;
			in->t_last_y = y;
			uint32_t t = ms_now();
			if (dy) {
				zwlr_virtual_pointer_v1_axis(in->ptr, t, WL_POINTER_AXIS_VERTICAL_SCROLL, wl_fixed_from_int(-dy));
				axis_source(in, WL_POINTER_AXIS_SOURCE_FINGER);
			}
			if (dx) {
				zwlr_virtual_pointer_v1_axis(in->ptr, t, WL_POINTER_AXIS_HORIZONTAL_SCROLL, wl_fixed_from_int(-dx));
				axis_source(in, WL_POINTER_AXIS_SOURCE_FINGER);
			}
		}
	} else {
		if (in->touch_n == 1)
			ptr_button(in, 0, BTN_LEFT, false);
		if (in->touch_n > 0)
			in->touch_n--;
		if (in->touch_n == 1 && in->ptr) {
			uint32_t t = ms_now();
			zwlr_virtual_pointer_v1_axis_stop(in->ptr, t, WL_POINTER_AXIS_VERTICAL_SCROLL);
			axis_source(in, WL_POINTER_AXIS_SOURCE_FINGER);
			zwlr_virtual_pointer_v1_axis_stop(in->ptr, t, WL_POINTER_AXIS_HORIZONTAL_SCROLL);
			axis_source(in, WL_POINTER_AXIS_SOURCE_FINGER);
		}
	}
	if (in->ptr)
		zwlr_virtual_pointer_v1_frame(in->ptr);
	wl_display_flush(in->wl->dpy);
}

/* The protocol lets the source come before or after the axis of a frame, but Hyprland and wlroots store it with the
 * axis named last, and Hyprland resets it with every axis event: so it has to follow each of them. Sent first, a finger
 * arrived as a mouse wheel and vice versa. */
static void axis_source(struct nx_input *in, uint32_t source) { zwlr_virtual_pointer_v1_axis_source(in->ptr, source); }

static void ptr_button(struct nx_input *in, int idx, uint32_t btn, bool down)
{
	if (!in->ptr)
		return;
	if (in->btn_down[idx] == down)
		return;
	in->btn_down[idx] = down;
	zwlr_virtual_pointer_v1_button(in->ptr, ms_now(), btn,
	                               down ? WL_POINTER_BUTTON_STATE_PRESSED : WL_POINTER_BUTTON_STATE_RELEASED);
}

static void ptr_move(struct nx_input *in, int x, int y)
{
	in->last_x = x;
	in->last_y = y;
	for (int i = 0; i < in->nptrs; i++) {
		const struct nx_rect *r = &in->ptrs[i].r;
		if (x >= r->x && y >= r->y && x < r->x + r->w && y < r->y + r->h) {
			if (in->ptr != in->ptrs[i].ptr)
				select_ptr(in, i);
			break;
		}
	}
	if (!in->ptr || in->w <= 0 || in->h <= 0)
		return;
	int lx = x - in->ox, ly = y - in->oy;
	if (lx < 0) lx = 0;
	if (ly < 0) ly = 0;
	if (lx >= in->w) lx = in->w - 1;
	if (ly >= in->h) ly = in->h - 1;
	zwlr_virtual_pointer_v1_motion_absolute(in->ptr, ms_now(), (uint32_t)lx, (uint32_t)ly,
	                                        (uint32_t)in->w, (uint32_t)in->h);
}

/* Make every wheel event look exactly like a physical notched wheel: axis_source(wheel) +
 * whole discrete steps (Hyprland turns them into axis_value120 = n*120, value = n*15).
 * Windows precision touchpads and hi-res wheels send fractions of 120; forwarded as plain
 * axis values they reach clients without value120, and Qt (and our shell's ScrollUtils)
 * then treat them as touchpad pixel scrolling with the opposite direction. So fractions are
 * accumulated per axis and emitted as whole notches. */
static int g_wheel_acc[2];
static void ptr_wheel(struct nx_input *in, uint32_t axis, int rot120)
{
	/* RDP: positive = away from the user (up / right). Wayland: positive = down / right. */
	int v = axis == WL_POINTER_AXIS_VERTICAL_SCROLL ? -rot120 : rot120;
	if (g_scroll_invert)
		v = -v;
	int *acc = &g_wheel_acc[axis == WL_POINTER_AXIS_VERTICAL_SCROLL ? 0 : 1];
	if ((*acc > 0 && v < 0) || (*acc < 0 && v > 0))
		*acc = 0; /* direction change: drop the leftover */
	*acc += v;
	int steps = *acc / 120;
	if (!steps)
		return;
	*acc -= steps * 120;
	uint32_t t = ms_now();
	zwlr_virtual_pointer_v1_axis_discrete(in->ptr, t, axis, wl_fixed_from_int(steps * 15), steps);
	axis_source(in, WL_POINTER_AXIS_SOURCE_WHEEL);
}

void nx_input_mouse(struct nx_input *in, uint16_t flags, uint16_t x, uint16_t y)
{
	if (!in->ptr)
		return;
	if (flags & (PTR_FLAGS_WHEEL | PTR_FLAGS_HWHEEL)) {
		drop_stale_meta(in);
		int rot = flags & WheelRotationMask;
		if (rot & PTR_FLAGS_WHEEL_NEGATIVE)
			rot -= 0x200;
		/* one line per scroll gesture: does it reach Hyprland as SUPER + wheel (= switch workspace)? */
		static uint32_t wheel_at, wheel_mods;
		uint32_t now = ms_now();
		if (now - wheel_at > 1000 || in->mods[0] != wheel_mods)
			NX_LOG("input: wheel %s rot %d at %d,%d mods 0x%x super %d/%d", flags & PTR_FLAGS_HWHEEL ? "h" : "v",
			       rot, in->last_x, in->last_y, in->mods[0], in->keys_down[KEY_LEFTMETA], in->keys_down[KEY_RIGHTMETA]);
		wheel_at = now;
		wheel_mods = in->mods[0];
		ptr_wheel(in, (flags & PTR_FLAGS_HWHEEL) ? WL_POINTER_AXIS_HORIZONTAL_SCROLL
		                                         : WL_POINTER_AXIS_VERTICAL_SCROLL,
		          rot);
		zwlr_virtual_pointer_v1_frame(in->ptr);
		wl_display_flush(in->wl->dpy);
		return;
	} else {
		if (flags & PTR_FLAGS_MOVE)
			ptr_move(in, x, y);
		bool down = flags & PTR_FLAGS_DOWN;
		if (flags & PTR_FLAGS_BUTTON1)
			ptr_button(in, 0, BTN_LEFT, down);
		if (flags & PTR_FLAGS_BUTTON2)
			ptr_button(in, 1, BTN_RIGHT, down);
		if (flags & PTR_FLAGS_BUTTON3)
			ptr_button(in, 2, BTN_MIDDLE, down);
	}
	zwlr_virtual_pointer_v1_frame(in->ptr);
	wl_display_flush(in->wl->dpy);
}

void nx_input_extmouse(struct nx_input *in, uint16_t flags, uint16_t x, uint16_t y)
{
	if (!in->ptr)
		return;
	if (flags & PTR_FLAGS_MOVE)
		ptr_move(in, x, y);
	bool down = flags & PTR_XFLAGS_DOWN;
	if (flags & PTR_XFLAGS_BUTTON1)
		ptr_button(in, 3, BTN_SIDE, down);
	if (flags & PTR_XFLAGS_BUTTON2)
		ptr_button(in, 4, BTN_EXTRA, down);
	zwlr_virtual_pointer_v1_frame(in->ptr);
	wl_display_flush(in->wl->dpy);
}

void nx_input_sync(struct nx_input *in, uint32_t f)
{
	/* TS_SYNC_EVENT: mstsc sends it whenever its window regains focus (after Alt+Tab, Win+L,
	 * Ctrl+Alt+Del on the Windows side) and then re-sends only keys that are really held. Drop
	 * everything, reset the modifiers to the client's lock state, and say so in the log. */
	bool caps = !!(f & KBD_SYNC_CAPS_LOCK), num = !!(f & KBD_SYNC_NUM_LOCK);
	int n = reset_keys(in, caps, num);
	NX_LOG("input: sync from client (caps %s, num %s): released %d held key(s), modifiers reset",
	       caps ? "on" : "off", num ? "on" : "off", n);
	wl_display_flush(in->wl->dpy);
}

void nx_input_release_all(struct nx_input *in, const char *why)
{
	int n = reset_keys(in, -1, -1);
	if (n)
		NX_LOG("input: released %d held key(s) (%s)", n, why);
	static const uint32_t btns[5] = { BTN_LEFT, BTN_RIGHT, BTN_MIDDLE, BTN_SIDE, BTN_EXTRA };
	for (int i = 0; i < 5; i++)
		ptr_button(in, i, btns[i], false);
	in->touch_n = 0; /* a client that left with a finger down never sends its "up" */
	if (in->ptr)
		zwlr_virtual_pointer_v1_frame(in->ptr);
	wl_display_flush(in->wl->dpy);
}

void nx_input_free(struct nx_input *in)
{
	if (!in)
		return;
	nx_input_release_all(in, "session end");
	/* Hyprland does not release keys or clear mods when a virtual keyboard goes away
	 * (protocols/VirtualKeyboard.cpp destroy(): only with input:virtualkeyboard:release_pressed_on_close)
	 * and the seat keeps the last modifiers it sent: leave everything at 0 first */
	zwp_virtual_keyboard_v1_modifiers(in->kbd, 0, 0, 0, 0);
	wl_display_flush(in->wl->dpy); /* requests are ordered: mods(0) reach Hyprland before the destroy */
	for (int i = 0; i < in->nptrs; i++)
		zwlr_virtual_pointer_v1_destroy(in->ptrs[i].ptr);
	zwp_virtual_keyboard_v1_destroy(in->kbd);
	xkb_state_unref(in->state);
	xkb_keymap_unref(in->keymap);
	xkb_context_unref(in->xkb);
	wl_display_flush(in->wl->dpy);
	free(in);
}
