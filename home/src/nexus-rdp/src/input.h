/* nexus-rdp: input injection interface (RDP events -> compositor).
 * One virtual keyboard per session; one output-bound virtual pointer per RDP monitor.
 * Mouse coordinates arrive in RDP desktop space and are routed to the monitor under them. */
#pragma once
#include "common.h"

struct nx_wl;
struct nx_output;
struct nx_input;

#define NX_INPUT_MAX_OUT 4

struct nx_input *nx_input_new(struct nx_wl *wl, const char *layout, const char *variant);
void nx_input_free(struct nx_input *in);
/* (re)build the keymap if layout/variant differ */
void nx_input_set_layout(struct nx_input *in, const char *layout, const char *variant);
/* outputs + their rects in RDP desktop coordinates (pointers are recreated as needed) */
void nx_input_set_outputs(struct nx_input *in, int n, struct nx_output *const *outs,
                          const struct nx_rect *rects);
void nx_input_key(struct nx_input *in, uint16_t rdp_flags, uint8_t scancode);
void nx_input_unicode(struct nx_input *in, uint16_t rdp_flags, uint16_t codepoint);
void nx_input_mouse(struct nx_input *in, uint16_t rdp_flags, uint16_t x, uint16_t y);
void nx_input_extmouse(struct nx_input *in, uint16_t rdp_flags, uint16_t x, uint16_t y);
void nx_input_rel(struct nx_input *in, int dx, int dy);
void nx_input_sync(struct nx_input *in, uint32_t rdp_lock_flags);
/* touch (RDPEI) mapped to pointer: id 0 drives the pointer, two fingers scroll */
void nx_input_touch(struct nx_input *in, int id, int x, int y, int state /*0 down 1 move 2 up*/);
/* release every held key/button and reset the modifiers (locks kept); logs when keys were held */
void nx_input_release_all(struct nx_input *in, const char *why);
void nx_input_set_scroll_invert(bool invert);
void nx_input_layout_from_lcid(uint32_t lcid, const char **layout, const char **variant);
