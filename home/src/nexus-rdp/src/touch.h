/* nexus-rdp: RDPEI multitouch / pen input */
#pragma once
#include <winpr/wtypes.h>
struct nx_peer;
struct nx_touch;
struct nx_touch *nx_touch_open(struct nx_peer *p);
HANDLE nx_touch_handle(struct nx_touch *t);
BOOL nx_touch_check(struct nx_touch *t);
void nx_touch_close(struct nx_touch *t);
