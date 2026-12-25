/* nexus-rdp: authentication helpers + brute-force protection */
#pragma once
#include "common.h"
/* PAM check of the session user's own password. true = ok */
bool nx_auth_pam(const char *user, const char *password);
/* rate limiting: per-IP lockout with exponential backoff + a global cap.
 * Covers both paths: PAM failures (PostConnect) and NLA failures (connection closed before
 * authentication completed). */
bool nx_auth_allowed(const char *ip);
void nx_auth_result(const char *ip, bool ok);
/* has this address signed in successfully since the server started? */
bool nx_auth_known(const char *ip);
