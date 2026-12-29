.pragma library
// Decisions of the lock screen, without a desktop (tests: ~/.config/nexusos/tests/lock)
// and, with the real LockContext.qml, by lock.cases.qml there. Any doubt means: stay locked.

// Every lock has its own number (epoch). A check (finger or password) keeps the number it was started under;
// its answer counts only while that same lock is up and nobody has been let in yet.
function mayGrant(ticket, epoch, locked, unlocking) {
    return locked === true && unlocking !== true && typeof ticket === "number" && ticket > 0 && ticket === epoch;
}

// May the sensor start listening now?
function mayListen(s) {
    return s.locked === true && s.enabled === true && s.awake === true
        && !s.unlocking && !s.active && !s.succeeded && s.failures < s.max;
}

// Why a fingerprint conversation ended without a match.
// noMatch: PAM_MAXTRIES (max-tries=1: exactly one finger was read and refused) or its message.
function classify(s) {
    if (s.noMatch) return { reason: "no-match", counts: true, streak: 0, retryMs: 400 };
    // nobody touched the sensor until pam_fprintd's own timeout: listen again
    if (s.took > s.timeoutMs - 10000) return { reason: "timeout", counts: false, streak: 0, retryMs: 500 };
    // sensor or daemon not ready: no try is lost; growing pause so it can't spin
    const streak = s.streak + 1;
    return { reason: "error", counts: false, streak: streak, retryMs: Math.min(30000, 1000 * Math.pow(2, streak)) };
}

// fprintd-list: { enrolled, sure }. A failed call says nothing about the fingers: keep what we knew.
function enrolled(exitCode, out, before) {
    if (exitCode === 0 && out.includes("Fingerprints for user")) return { enrolled: true, sure: true };
    if (exitCode === 0 && /no fingers enrolled/i.test(out)) return { enrolled: false, sure: true };
    return { enrolled: before === true, sure: false };
}

// A lock request: "lock", "relock" (someone was just being let in: they are not any more) or "ignore".
function onLockRequest(locked, unlocking, pending) {
    if (locked) return unlocking ? "relock" : "ignore";
    return pending ? "ignore" : "lock";
}

// Tries already used, when the shell comes back to a screen that was locked.
function restoredFailures(wasLocked, saved, max) {
    if (!wasLocked) return 0;
    return Number.isInteger(saved) && saved >= 0 ? Math.min(saved, max) : max;
}

// The answer of `nexus-lock --state`. Anything unknown counts as locked.
function sessionState(text) {
    const t = String(text ?? "").trim();
    return t === "open" || t === "standin" || t === "standin-unsure" ? t : "locked";
}

// A shell starts: lock (the usual way) | relock (take over a locked session, covered) | wait (for the stand-in) | open
//   session: from sessionState(); known in this Hyprland session beats what the last shell wrote down
//   fresh: a new Hyprland session (login, or Hyprland died); then the notes of the last one count: it was locked
function atStart(session, fresh, lockOnStart, wasLocked) {
    if (session === "standin" || session === "standin-unsure") return "wait";
    if (session !== "open") return "relock";
    return fresh && (lockOnStart === true || wasLocked === true) ? "lock" : "open";
}
