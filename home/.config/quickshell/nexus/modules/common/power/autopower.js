.pragma library
// What to do with the power mode and the screen brightness when the charger is pulled out or put back, and when the
// battery gets low. Only decisions, no side effects: services/Battery.qml carries them out and keeps `memory` on disk,
// so that a restart on battery still knows what to go back to.
// Rules: plugging in always brings back what the charger had; a choice made by hand on battery counts for that time on
// battery only, one made on the charger stays. A computer that already saves more than asked is left alone on battery.

const modes = ["power-saver", "balanced", "performance"]; // slow to fast
const slower = (a, b) => modes.indexOf(b) >= 0 && modes.indexOf(b) < modes.indexOf(a) ? b : a;
const near = (a, b) => Math.abs(a - b) < 0.016; // the hardware rounds to whole percent

// The moment the plug moves is noted at once (Battery.qml): `before` on unplugging, `then` on plugging in. The decisions here
// come a few seconds later, and a choice made in between belongs to the side the computer is on.

// state: { onBattery, low, autoSaver, onBatteryMode ("keep" or a mode), mode, then: the mode when the charger came in ("" = not known) }
// memory: { set: what the battery asked for, before: what the charger had } ("" = nothing)
// -> { mode: the mode to switch to or "", set, before: the new memory }
function profile(state, memory) {
    const wish = modes.includes(state.onBatteryMode) ? state.onBatteryMode : "";
    if (!state.onBattery) {
        const byHand = !!state.then && state.then !== state.mode; // chosen since the charger came in
        const back = memory.before !== "" && memory.before !== state.mode && !byHand && (memory.set !== "" || wish !== "");
        return { mode: back ? memory.before : "", set: "", before: "" };
    }
    const saver = state.low && state.autoSaver;
    const wanted = saver ? "power-saver" : wish;
    if (wanted !== "" && wanted === memory.set) return { mode: "", set: memory.set, before: memory.before };
    const mine = memory.set !== "" && state.mode === slower(memory.set, memory.before); // still what was switched on here
    if (wanted === "")
        return { mode: mine && memory.before !== state.mode ? memory.before : "", set: "", before: "" };
    const before = memory.before || state.mode;
    if (memory.set === "" && state.mode !== before && !saver) return { mode: "", set: wanted, before: before }; // chosen since unplugging
    const to = slower(wanted, before);
    return { mode: (mine && to !== state.mode) || slower(state.mode, to) !== state.mode ? to : "", set: wanted, before: before };
}

// state: { onBattery, enabled, percent (of the current brightness), brightness 0..1, then: brightness when the charger came in or the panel came back (0 = not known) }
// memory: { set, before } (0 = nothing; set -1 = the charger was in while the panel was gone, `before` is still owed) -> { brightness: the value to set or 0, set, before }
function dim(state, memory) {
    if (!state.onBattery) {
        const byHand = state.then > 0 && !near(state.then, state.brightness);
        const back = memory.before > 0 && !near(memory.before, state.brightness) && !byHand && (memory.set !== 0 || state.enabled);
        return { brightness: back ? memory.before : 0, set: 0, before: 0 };
    }
    if (!state.enabled) return { brightness: memory.set < 0 || memory.set > 0 && near(state.brightness, memory.set) ? memory.before : 0, set: 0, before: 0 };
    if (memory.set > 0) return { brightness: 0, set: memory.set, before: memory.before };
    const before = memory.before || state.brightness;
    const to = Math.round(before * state.percent) / 100;
    if (memory.set < 0 && !(state.then > 0 && !near(state.then, state.brightness))) { const v = before < 0.3 || to >= before ? before : to; return { brightness: v, set: v, before: before }; }
    if (!near(before, state.brightness) || before < 0.3 || to >= before) return { brightness: 0, set: state.brightness, before: before }; // moved by hand, or already dim
    return { brightness: to, set: to, before: before };
}

// The plug or the panel moved: the new memory and what was there at that moment. `value` is the mode or the brightness now,
// `then` the note of the last move, `none` "" or 0.
function moved(onBattery, value, then, memory, none) {
    if (!onBattery) return { set: memory.set, before: memory.before, then: value };
    // on battery again before anything was decided: a choice made on the charger is the charger's, a loose plug is nothing
    const chosen = then !== none && (typeof value === "number" ? !near(value, then) : value !== then);
    if (chosen || memory.before === none) return { set: none, before: value, then: none };
    return { set: memory.set, before: memory.before, then: none };
}
