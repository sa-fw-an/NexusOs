/* nexus-rdp: the client's camera as a V4L2 camera of this computer (MS-RDPECAM -> v4l2loopback) */
#pragma once
#include "common.h"

struct nx_peer;
struct nx_cam;

/* looks for the loopback device and starts the camera thread; without the device there is no camera, nothing else changes */
void nx_cam_init(void);
/* gives the device back; no client may have a camera open any more */
void nx_cam_exit(void);
struct nx_cam *nx_cam_open(struct nx_peer *p); /* the dynamic channels are ready */
void nx_cam_close(struct nx_cam *c);
/* locked screen: every camera off until it is unlocked */
void nx_cam_set_locked(bool locked);
