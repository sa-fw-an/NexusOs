/* nexus-rdp: when may virtual screens be created? (see gate.c) */
#pragma once
#include "peer.h"

/* NULL = now. Otherwise a short text for the person who waits; *secs = expected seconds, 0 = unknown. */
const char *nx_gate(struct nx_server *srv, uint64_t waited_us, int *secs);

/* a plain picture with a message, for a client that has signed in but has no screens yet */
void nx_waitpic_show(struct nx_peer *p, const char *text, int secs);
