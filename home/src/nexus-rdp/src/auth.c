/* nexus-rdp: PAM password check (used for TLS-only security; NLA uses the SAM file) */
#include <pwd.h>
#include <security/pam_appl.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include "auth.h"

static int conv(int n, const struct pam_message **msg, struct pam_response **resp, void *data)
{
	struct pam_response *r = calloc((size_t)n, sizeof(*r));
	if (!r)
		return PAM_BUF_ERR;
	for (int i = 0; i < n; i++)
		if (msg[i]->msg_style == PAM_PROMPT_ECHO_OFF || msg[i]->msg_style == PAM_PROMPT_ECHO_ON)
			r[i].resp = strdup((const char *)data);
	*resp = r;
	return PAM_SUCCESS;
}

bool nx_auth_pam(const char *user, const char *password)
{
	struct passwd *pw = getpwuid(getuid());
	if (!pw || !user || !password || strcmp(user, pw->pw_name) != 0) {
		NX_ERR("auth: user '%s' is not the session user", user ? user : "");
		return false;
	}
	struct pam_conv pc = { conv, (void *)password };
	pam_handle_t *ph = NULL;
	int rc = pam_start("nexus-rdp", user, &pc, &ph);
	if (rc == PAM_SUCCESS)
		rc = pam_authenticate(ph, PAM_SILENT | PAM_DISALLOW_NULL_AUTHTOK);
	if (rc == PAM_SUCCESS)
		rc = pam_acct_mgmt(ph, PAM_SILENT);
	pam_end(ph, rc);
	return rc == PAM_SUCCESS;
}

/* ---------------- rate limiting ---------------- */
#define NX_AUTH_SLOTS 64
#define NX_AUTH_WINDOW_US (10ull * 60 * 1000000)  /* failures counted over 10 min */
#define NX_AUTH_PER_IP 5                          /* failures before an IP is locked */
#define NX_AUTH_GLOBAL 20                         /* failures (all IPs) before global lock */
#define NX_AUTH_GLOBAL_LOCK_US (5ull * 60 * 1000000)

struct auth_slot {
	char ip[64];
	unsigned fails;
	unsigned lockouts;
	uint64_t first_fail, locked_until, last_seen;
};
static struct auth_slot slots[NX_AUTH_SLOTS];
static uint64_t g_fail_t[NX_AUTH_GLOBAL];
static unsigned g_fail_i;
static uint64_t g_locked_until;

static struct auth_slot *slot_for(const char *ip, bool create)
{
	struct auth_slot *oldest = &slots[0];
	for (int i = 0; i < NX_AUTH_SLOTS; i++) {
		if (!strcmp(slots[i].ip, ip))
			return &slots[i];
		if (slots[i].last_seen < oldest->last_seen)
			oldest = &slots[i];
	}
	if (!create)
		return NULL;
	memset(oldest, 0, sizeof(*oldest));
	snprintf(oldest->ip, sizeof(oldest->ip), "%s", ip);
	return oldest;
}

bool nx_auth_allowed(const char *ip)
{
	uint64_t now = nx_now_us();
	if (g_locked_until > now) {
		NX_LOG("auth: global lockout active (%llu s left), rejecting %s",
		       (unsigned long long)((g_locked_until - now) / 1000000), ip);
		return false;
	}
	struct auth_slot *s = slot_for(ip ? ip : "?", false);
	if (s && s->locked_until > now) {
		NX_LOG("auth: %s locked out for %llu more s", ip,
		       (unsigned long long)((s->locked_until - now) / 1000000));
		return false;
	}
	return true;
}

void nx_auth_result(const char *ip, bool ok)
{
	uint64_t now = nx_now_us();
	struct auth_slot *s = slot_for(ip ? ip : "?", true);
	s->last_seen = now;
	if (ok) {
		s->fails = 0;
		s->lockouts = 0;
		return;
	}
	if (!s->fails || now - s->first_fail > NX_AUTH_WINDOW_US) {
		s->fails = 0;
		s->first_fail = now;
	}
	s->fails++;
	/* Loopback = everyone arriving through the Cloudflare tunnel (cloudflared connects from
	 * 127.0.0.1), so one bucket is shared by all remote users. Stricter (3 failures) but much
	 * shorter (30 s doubling to 5 min) so a stranger can't lock the owner out for an hour;
	 * Cloudflare Access already authenticates people before they reach this port. */
	bool tunnel = !strncmp(s->ip, "127.", 4) || !strcmp(s->ip, "::1") || !strcmp(s->ip, "::ffff:127.0.0.1");
	unsigned limit = tunnel ? 3 : NX_AUTH_PER_IP;
	NX_LOG("auth: failure %u/%u from %s%s", s->fails, limit, s->ip, tunnel ? " (tunnel)" : "");
	if (s->fails >= limit) {
		unsigned sh = s->lockouts < 6 ? s->lockouts : 6;
		unsigned secs = tunnel ? 30u << sh : 60u << sh; /* LAN: 1, 2, 4 ... 60 min */
		if (tunnel && secs > 300)
			secs = 300;
		if (!tunnel && secs > 3600)
			secs = 3600;
		s->locked_until = now + (uint64_t)secs * 1000000;
		s->lockouts++;
		s->fails = 0;
		NX_ERR("auth: %s locked out for %u s after repeated failures", s->ip, secs);
	}
	/* global: NX_AUTH_GLOBAL failures within the window from anywhere */
	uint64_t oldest = g_fail_t[g_fail_i % NX_AUTH_GLOBAL];
	g_fail_t[g_fail_i++ % NX_AUTH_GLOBAL] = now;
	if (oldest && now - oldest < NX_AUTH_WINDOW_US) {
		g_locked_until = now + NX_AUTH_GLOBAL_LOCK_US;
		NX_ERR("auth: %d failures in 10 min from all clients: global lockout for 5 min", NX_AUTH_GLOBAL);
	}
}
