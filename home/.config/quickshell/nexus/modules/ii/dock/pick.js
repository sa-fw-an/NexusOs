.pragma library
// Which window a click on an app's icon brings to the front: tests/window-dock.test.mjs.
//   app not in front: its window used last on the screen, else the one minimized last (macOS, KDE, Dash to Dock)
//   app in front: round its windows on the screen; with nothing else there, the one minimized last. It never does nothing
//   while another window of the app is waiting.
// wins: [{ addr, hist (0 = used last), min (minimized), active }] -> address, "" = nothing to do
function pick(wins) {
    const used = l => l.slice().sort((a, b) => a.hist - b.hist);
    const seen = used(wins.filter(w => !w.min)), mini = used(wins.filter(w => w.min));
    if (!seen.some(w => w.active)) return (seen[0] ?? mini[0])?.addr ?? "";     // a minimized one can still be marked active
    if (seen.length > 1) return seen.filter(w => !w.active).pop()?.addr ?? "";
    return mini[0]?.addr ?? "";
}
