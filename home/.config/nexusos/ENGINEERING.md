# NexusOS engineering conventions

How NexusOS code is laid out, written, linted and deployed. These rules are copied from proven sources, not
invented: Qt's own QML docs, the Quickshell guide, and the Quickshell shells that do this well
(caelestia-dots/shell, DankMaterialShell, basecamp/omarchy, end-4/dots-hyprland, noctalia). Each rule names its source.
Read this together with `DESIGN.md` (look) and `CREDITS.md` (provenance).

## 1. File layout

| Path | What lives there |
|---|---|
| `~/.config/quickshell/nexus/` | The main shell (`qs -c nexus`), forked from end-4 "ii". `shell.qml` loads `panelFamilies/NexusFamily.qml`, which lazy-loads each surface through `PanelLoader` (a `LazyLoader`). |
| `nexus/services/` | Singletons (`pragma Singleton` + `Singleton {}` root): data and system access. No UI. |
| `nexus/modules/common/` | Shared, UI-agnostic code: `Appearance.qml` (all tokens), `Config.qml` (JsonAdapter over `~/.config/nexusos/config.json`), `Directories.qml`, `functions/` (pure helpers), `models/`, `utils/`, `widgets/` (shared components). |
| `nexus/modules/ii/<surface>/` | One folder per shell surface: bar, dock, lock, notifications, OSD, overview, region selector, session, background widgets. |
| `nexus/modules/settings/` | The Settings app (the design reference). Reusable rows and controls are in `settings/components/`. |
| `nexus/modules/waffle/` | Upstream Windows-style family. **Not loaded**; only `waffle/looks` is used (by `CalendarView`). Do not add code here. |
| `nexus/scripts/` | Shell/Python helpers called by services through `Process`. |
| `~/.config/quickshell/{spotlight,mission,snap,nexus-splash}/` | Separate Quickshell configs (own daemons). They can't import nexus singletons, so they read tokens through `Tokens.qml`. |
| `~/.config/hypr/` | Hyprland **Lua** config: `hyprland/*.lua` (upstream defaults), `custom/*.lua` (NexusOS). |
| `~/.local/bin/nexus-*` | NexusOS command-line tools (smoke test, lint, update, shot mode, late start ...). |
| `~/.config/nexusos/` | Docs (`DESIGN`, `DONE`, `ENGINEERING`, `CREDITS`), `config.json`, theme scripts, `lint-baseline.tsv`. |
| `~/.local/share/nexus-backups/<batch>-<ts>/` | Every deploy's backup with its `revert.sh`. |

## 2. QML conventions

1. **Object attribute order**: id, property declarations, signals, functions, then property bindings, then child objects, then
   `component` definitions, with a blank line between groups.
   Source: [Qt QML coding conventions](https://doc.qt.io/qt-6/qml-codingconventions.html); enforced in caelestia by
   `scripts/qml-lint-conventions.py`.
2. **`pragma ComponentBehavior: Bound`** goes in every new file that has a delegate, `Component {}` or `component X:`.
   With it, outer ids are safe to use inside delegates and qmllint can check them. Model data then **must** come in through
   `required property` declarations (`required property var modelData`, `required property int index`). Context
   properties (`model.x`, a bare `modelData`) stop working, which is why the pragma is only added where qmllint shows zero
   unqualified accesses. Qt's default will become Bound in a future release.
   Sources: [Qt document structure, ComponentBehavior](https://doc.qt.io/qt-6/qtqml-documents-structure.html);
   used by caelestia in 149 of 282 files and by DMS in 562 of 1418.
   Exception: an inline `component X:` in a Bound file can't be instantiated from another file.
3. **Qualify every lookup**: write `root.foo`, `card.modelData` and `parent.width`, never a bare `foo` that resolves through
   scope. qmllint's `unqualified` warning is the check. Source: Qt coding conventions ("reference parent properties
   explicitly by id").
4. **Required properties instead of implicit context**: a component that needs data declares it `required`.
   Source: [Qt best practices](https://doc.qt.io/qt-6/qtquick-bestpractices.html); Quickshell guide.
5. **Bindings, not imperative assignment**: write `color: active ? a : b`, not `Component.onCompleted: color = ...`.
   Assigning to a bound property **destroys the binding** silently. If a value must be set from code and also stay
   reactive, use `Binding { when: ... }`, `states`, or `Qt.binding(() => ...)`.
   Sources: Qt best practices ("Prefer declarative bindings over imperative assignments");
   [Quickshell QML guide](https://quickshell.org/docs/v0.2.0/guide/qml-language/).
6. **Keep hot bindings cheap**: a binding re-runs whenever any dependency changes, so keep loops, `JSON.parse`, regexes,
   `Array.map/filter` over big lists and string building out of bindings that change often (per-frame animation values,
   audio levels, cursor position, workspace events). Compute once in a service or a `readonly property` that depends on
   the source data only. Cache repeated lookups in locals inside functions.
   Source: [Qt QML performance](https://doc.qt.io/qt-6/qtquick-performance.html).
7. **Typed properties and functions**: use `int`, `real`, `bool`, `string`, `color`, `list<T>`, or a QML type, and save
   `var` for real JS objects. Annotate functions: `function pick(i: int): string`. Typed code gets checked by qmllint and
   compiled by qmlsc. Source: Qt best practices ("Type safety"); qmllint `prefer-non-var-properties`.
8. **Name signal handler parameters**: write `onClicked: mouse => ...`. Don't declare parameters a signal doesn't have
   (`onCanceled: (event) => ...` is wrong; qmllint `signal-handler-parameters`). Source: Qt coding conventions.
9. **Lazy loading**: windows and popups go in a `LazyLoader` (Quickshell; `loading: true` to preload, `active` to show).
   A heavy in-window part uses a `Loader { active: ...; asynchronous: true }`. Tiny items don't get a Loader.
   Large images set `sourceSize` and `asynchronous: true`. Sources:
   [Quickshell LazyLoader](https://quickshell.org/docs/v0.2.0/types/Quickshell/LazyLoader), Qt performance.
10. **Services are singletons with no UI**: `pragma Singleton` and a `Singleton {}` root in `services/`, imported as
    `import qs.services`. A service polls or runs processes only while something uses it (ref-counted, like caelestia's
    `Audio`/`Players` services and the hotpath `ServiceRef` pattern). Don't poll while the screen is locked, DPMS-off or
    the surface is hidden. Sources: Quickshell guide (Singletons); caelestia `services/`; DMS `Services/`.
11. **Imports**: use `qs.*` module imports (`import qs.modules.common`), not relative paths
    (Quickshell: "much more LSP friendly"). Don't leave unused imports (qmllint `unused-imports`).
12. **Tokens only**: colours, radii, font sizes and durations come from `Appearance` (nexus) or `Tokens` (spotlight/snap).
    A literal colour, radius or pixel size is a token leak (`nexus-lint` counts them). See DESIGN.md.
13. **Never build a shell command from untrusted text.** Wrong: `["bash","-c", \`curl '${url}'\`]`.
    Right: pass values as positional arguments, `["bash","-c",'curl -sSL "$1" -o "$2"',"nexus",url,file]` (as
    `services/media/MediaIsland.qml` does), or use an argv array with no shell at all. `StringUtils.shellSingleQuoteEscape`
    is the last resort. URLs, titles, file names, clipboard text and MPRIS metadata are all untrusted.
14. **Parse defensively**: put `JSON.parse` in `try/catch`, use `?.` and `??` on data from processes, files and D-Bus, and
    give `FileView` a `printErrors: false` + `onLoadFailed` path when the file may not exist yet.
15. **Names**: don't shadow base properties (`scale`, `state`, `palette`, `data`, `resources`, `spacing`) with new
    properties, and don't name a property `onSomething` (it is parsed as a signal handler). qmllint flags these as
    `property-override`, `id-shadows-member` and `signal-handler-name-clash`.
16. **Logging**: `console.warn("[Component] message")` for real problems; no `console.log` in paths that run per event or
    per frame. DMS bans `console.*` in favour of a Log service; NexusOS doesn't have one yet, so keep logs rare and
    prefixed.
17. **Format**: `qmlformat -i File.qml` with the existing `nexus/.qmlformat.ini`, **only on files you are already
    changing** (a mass reformat conflicts with every other lane's merge).
18. **File size**: a file over ~800 lines or ~40 functions gets split by feature into a folder of components plus a
    service. Caelestia's launcher is 15 files and 1 640 lines; NexusOS Spotlight is one 2 639-line file.

## 3. Shell conventions (`nexus-*`, `scripts/*.sh`, hypr scripts)

Sources: [Google Shell Style Guide](https://google.github.io/styleguide/shellguide.html),
[ShellCheck wiki](https://www.shellcheck.net/wiki/), and DMS's pre-commit shellcheck hook.

1. Shebang `#!/usr/bin/env bash` (or `#!/bin/sh` for POSIX-only). A header comment says what the script does, its usage
   and its side effects.
2. **New bash scripts start with `set -euo pipefail`.** Watch the traps:
   - `cmd | head -1` under `pipefail` fails when `cmd` gets SIGPIPE, so add `|| true` or avoid the pipe;
   - `x=$(tool | awk ...)` aborts the script when `tool` fails, so write `x=$(...) || x=""` when failure is normal;
   - use `${1:-}` and `${VAR:-default}` for optional values under `-u`.
   Existing scripts get strict mode only after these cases are checked (the login and boot path stays as it is).
3. Quote every expansion: `"$var"`, `"$(cmd)"`, `"/proc/$pid/status"`. Leave a value unquoted only when word splitting is
   intended, and then add `# shellcheck disable=SC2086  # reason`.
4. `A && B || C` is not if/else (SC2015). Use `if`. Never end a script with `[ cond ] && action`: when the condition is
   false, the whole script exits 1.
5. Temporary files: `mktemp` + `trap 'rm -f "$f"' EXIT`. Shared state: write `file.tmp` then `mv` (atomic), and guard
   concurrent writers with `flock`.
6. Never `eval` untrusted input. Passwords never appear in argv (pipe them in on stdin).
7. Keep it light: the laptop resets under load, so poll every 5 s or slower, start login work with `nexus-late-start`, and
   run heavy jobs under `nice`/`ionice`.
8. shellcheck must be clean apart from the DMS exclusions (SC2164 SC2001 SC2012 SC2317) and an unfollowable `source`
   (SC1091).

## 4. Lua (Hyprland config)

- Everything is `local` unless it is in the `globals` list in `~/.config/hypr/.luacheckrc`. A new shared global goes
  into that list, in the same change. `hl` is the compositor API (read-only, except in `settings-ui-lib.lua`).
- Style follows `~/.config/hypr/stylua.toml` (4 spaces, double quotes, 120 columns). Check with `stylua --check`.
  Reformat a whole file only when you own it.
- Syntax errors break the compositor config, so lint before saving. Never run `hyprctl reload` (programme rule);
  Hyprland picks up Lua changes itself.

## 5. Recipes

### Add a service
1. Research first: find the same service in caelestia `services/`, DMS `quickshell/Services/` or end-4
   `ii/services/`. Copy and adapt it, keep its licence header, and add a `CREDITS.md` entry.
2. Create `nexus/services/Foo.qml` with `pragma Singleton`, `pragma ComponentBehavior: Bound`, `import Quickshell`
   and a `Singleton { id: root ... }` root. Expose typed `readonly property` values and functions.
3. Do the work through `Process`/`FileView`/D-Bus with argv arrays (rule 13) and defensive parsing (rule 14). Start
   polling only while something uses the service (ref-count), and stop while locked or DPMS-off.
4. Put user settings in `Config.qml` with defaults. Run `nexus-lint nexus/services/Foo.qml`.

### Add a widget or component
1. Check `modules/common/widgets/` and `modules/settings/components/` first; reuse or extend before you write.
2. Use `required property` for inputs and `Appearance` for every token. Add the Bound pragma if the file has delegates.
3. Shared widgets go in `modules/common/widgets/`; a widget used by one surface stays in that surface's folder.

### Add a surface (window, panel, popup)
1. Create `modules/ii/<surface>/<Surface>.qml` with a `PanelWindow` (or `FloatingWindow`), and an `IpcHandler` for
   open/close/toggle so it also works without a screen.
2. Register it in `panelFamilies/NexusFamily.qml` as `PanelLoader { component: Surface {} }` (lazy).
3. Follow the Settings look (DESIGN.md "Windows"), the motion spec (`Appearance.animation`).

## 6. Lint flow: `nexus-lint`

```
nexus-lint                      # everything: QML, shell, Lua, Python syntax, token leaks, secrets
nexus-lint path/A.qml path/b.sh # only these files (use this on the laptop)
nexus-lint --only qml -v        # one section, every finding
nexus-lint --update-baseline    # accept today's counts after a cleanup
```
- **QML**: runs `qmllint` over a generated `qs.*` module tree (what Quickshell builds at run time), with the
  per-config `.qmllint.ini`. It filters the same Quickshell metadata false positives as caelestia's `lint.yml`.
- **Shell**: `shellcheck` with DMS's exclusions. **Lua**: `luacheck` with `~/.config/hypr/.luacheckrc`, falling back to
  `luac -p`. **Python**: syntax only, writes nothing.
- **Tokens**: the consistency audit's literal patterns (HEX, RADIUS, FONTPX ...). **Secrets**: API keys and private keys
  in config or scripts (the value is never printed).
- **Ratchet**: `~/.config/nexusos/lint-baseline.tsv` holds the count per (tool, category, file). If a count goes up,
  the run fails with exit 1; errors fail with exit 2. Fix the finding, or (only for a reviewed false positive)
  add a `// qmllint disable <category>` or `# shellcheck disable=SCxxxx  # reason` comment on that line.
- Where to run it: the full run takes about 25 s of one core. Run it on the dev machine against the mirror
  (`NEXUS_LINT_ROOT=<mirror> NEXUS_LINT_QT_QML=<dir with Quickshell/> nexus-lint`), and on the laptop only with file
  arguments.

## 7. Deploy flow

1. **Mirror**: work on a snapshot of the live files (`scratchpad/mirror-live/`), never on the laptop directly.
2. **Stage** a batch folder: `base/` (the snapshot of every file you change), `ours/` (your version), `new/` (files you
   add), `MANIFEST.tsv`, `deploy.sh`, `CHECK.md`. Lint `ours/` with nexus-lint before you ship.
3. **deploy.sh** (template: `batch/code/deploy.sh`, `batch/hotpath/deploy.sh`):
   - takes `flock ~/.cache/nexus-deploy.lock` and checks `qs -c nexus ipc call lock isLocked` is `false`;
   - merges each file three ways (`git merge-file ours base live`) and skips conflicts, never overwriting them;
   - backs up to `~/.local/share/nexus-backups/<batch>-<ts>/` and writes a `revert.sh`;
   - writes atomically (temp file + `mv`), then runs `sync`; it **never reloads** anything.
4. **One reload** per config, by the coordinator, at most every 5 minutes. Writing QML makes Quickshell hot-reload
   that config by itself, so batch your writes.
5. **Verify**: `qs -c <cfg> log -t 120` (no new WARN/ERROR), `nexus-smoke` (0 new FAIL), a screenshot of each touched
   surface.

## 8. Rules for agents (hard)

- Read `DESIGN.md`, `DONE.md`, this file and the batch's `CHECK.md` before you change anything.
- **Research before code**: copy or adapt a proven implementation and credit it. New code needs a written reason.
- Edit only the files your lane owns. Re-read a shared file (`Appearance`, `Config`, `GlobalStates`, `shell.qml`) right
  before you patch it, and patch only your lines.
- Work on the mirror and deploy with a batch. Never edit live files by hand over ssh.
- Never: `hyprctl reload`, create or remove outputs, reboot, touch sshd/NetworkManager/cloudflared/boot/watchdog,
  touch `~/src/nexus-rdp`, or open test windows on the user's visible workspace.
- Light load on the laptop: no compiles, no full lint runs, poll every 5 s or slower, read logs with `-t`.
- A change is finished only when nexus-lint shows nothing above the baseline for your files, the log is clean,
  nexus-smoke has no new FAIL, and DONE.md is ticked with evidence.

## 9. References

- Qt 6: [QML coding conventions](https://doc.qt.io/qt-6/qml-codingconventions.html) ·
  [Qt Quick best practices](https://doc.qt.io/qt-6/qtquick-bestpractices.html) ·
  [QML document structure / ComponentBehavior](https://doc.qt.io/qt-6/qtqml-documents-structure.html) ·
  [QML performance](https://doc.qt.io/qt-6/qtquick-performance.html) ·
  [qmllint](https://doc.qt.io/qt-6/qtqml-tooling-qmllint.html) · [qmlformat](https://doc.qt.io/qt-6/qtqml-tooling-qmlformat.html)
- Quickshell: [QML language guide](https://quickshell.org/docs/v0.2.0/guide/qml-language/) ·
  [LazyLoader](https://quickshell.org/docs/v0.2.0/types/Quickshell/LazyLoader)
- Shells: caelestia-dots/shell (`.qmllint.ini`, `.github/workflows/lint.yml`, `check-format.yml`,
  `scripts/qml-lint-conventions.py`) · basecamp/omarchy (`shell/.qmllint.ini`, `test/shell.d/qmllint-test.sh`) ·
  AvengeMedia/DankMaterialShell (`.pre-commit-config.yaml`: shellcheck, `no-console-in-qml`; `make lint-qml`) ·
  end-4/dots-hyprland (upstream of nexus).
- Shell: [Google Shell Style Guide](https://google.github.io/styleguide/shellguide.html) ·
  [ShellCheck](https://www.shellcheck.net/wiki/). Lua: [luacheck](https://luacheck.readthedocs.io/) ·
  [StyLua](https://github.com/JohnnyMorganz/StyLua).
