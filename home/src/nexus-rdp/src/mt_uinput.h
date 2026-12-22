/* nexus-rdp: real multitouch via a uinput touchscreen per RDP monitor (needs /dev/uinput
 * write access: the `input` group on NexusOS). Hyprland maps it to its output by name. */
#pragma once
#include "common.h"
struct nx_mt;
struct nx_mt *nx_mt_new(int index, const char *output, int w, int h);
/* state: 0 down, 1 move, 2 up; x/y in monitor pixels; id = RDP contact id */
void nx_mt_contact(struct nx_mt *mt, int id, int x, int y, int state);
void nx_mt_free(struct nx_mt *mt);
int nx_mt_width(struct nx_mt *mt);
int nx_mt_height(struct nx_mt *mt);
