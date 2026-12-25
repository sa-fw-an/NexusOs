/* nexus-rdp: virtual monitor management (Hyprland headless outputs) */
#pragma once
#include "common.h"

int nx_outputs_create(const char *name, int w, int h, int refresh, double scale,
                      const char *position);
int nx_outputs_set_mode(const char *name, int w, int h, int refresh, double scale,
                        const char *position);
int nx_outputs_remove(const char *name);
/* move a workspace to a monitor / focus it (best effort) */
int nx_outputs_focus(const char *name);
/* right edge (logical px) of all non-RDP monitors, for placing RDP-n next to them */
int nx_outputs_base_x(void);
bool nx_outputs_cursorpos(int *x, int *y);
/* is an internal panel (eDP*) currently powered (dpms on and enabled)? */
bool nx_outputs_internal_active(void);
/* move every workspace from monitor `from` to `to` (lid-closed takeover) */
int nx_outputs_move_workspaces(const char *from, const char *to);
/* after the last client has left, if the computer has a screen of its own that is on: give it keyboard and pointer
 * (false: there is none), move the windows there, and back to where they were when a client reconnects */
bool nx_outputs_focus_home(void);
bool nx_outputs_windows_home(void);
void nx_outputs_windows_back(const char *first);
