#!/usr/bin/env python3
"""NexusOS: VS Code (and forks) follow the palette, with the same surfaces as GTK, Qt and the title bars.
Writes a local colour-theme extension with two themes, "NexusOS Dark" and "NexusOS Light", into every editor's
extensions folder. settings.json picks them (preferredDark/LightColorTheme + autoDetectColorScheme), so the
light/dark switch is VS Code's own and this only has to run when the palette changes (apply-app-theme.sh).

  colours : ~/.config/gtk-4.0/gtk.css, the one generated file that always holds both the light and the dark roles
  syntax  : vscode/{dark,light}.json = the stock Dark Modern / Light Modern token colours and leftover UI keys

Adapted from Omarchy bin/omarchy-theme-set-vscode (MIT): local extension, registration in extensions.json, version
from the content (so a running editor drops its cached copy), "_watch" with an in-place rewrite. Role map adapted
from DankMaterialShell matugen/templates/vscode-color-theme-*.json (MIT). Base themes: microsoft/vscode (MIT).
"""
import json, os, re, sys, tempfile, zlib

HOME = os.path.expanduser("~")
HERE = os.path.dirname(os.path.abspath(__file__))
NAME, EXT_ID = "nexusos-theme", "local.nexusos-theme"
EDITORS = (".vscode", ".vscode-insiders", ".vscode-oss", ".cursor", ".windsurf")


def tokens(mode):
    """nx_* hex roles of one mode from the generated GTK 4 stylesheet"""
    css = open(os.path.join(HOME, ".config/gtk-4.0/gtk.css"), encoding="utf-8").read()
    block = css.split("(prefers-color-scheme: %s)" % mode, 1)[1].split("@media", 1)[0]
    out = dict(re.findall(r"@define-color nx_(\w+) (#[0-9a-fA-F]{6});", block))
    for name, a, b, t in re.findall(r"@define-color nx_(\w+) mix\(#([0-9a-fA-F]{6}), #([0-9a-fA-F]{6}), ([\d.]+)\);", block):
        out[name] = "#" + "".join("%02x" % round(int(a[i:i + 2], 16) * (1 - float(t)) + int(b[i:i + 2], 16) * float(t)) for i in (0, 2, 4))
    return out


def ui(c):
    """workbench keys per role"""
    clear = "#00000000"
    line = c["outline_variant"] + "99"   # hairline, as the GTK border (60 %)
    hover, active = c["on_surface"] + "12", c["on_surface"] + "1f"
    keys = [
        # window surface: title, menu and activity bars, side bar, tabs strip, status bar
        (c["bg"], "titleBar.activeBackground titleBar.inactiveBackground activityBar.background sideBar.background "
                 "sideBarSectionHeader.background editorGroupHeader.tabsBackground tab.inactiveBackground "
                 "statusBar.background statusBar.noFolderBackground statusBar.inactiveBackground "
                 "editorGroupHeader.connectedTabsBackground welcomePage.background"),
        # content surface
        (c["surface"], "editor.background editorGutter.background tab.activeBackground tab.hoverBackground "
                      "tab.unfocusedHoverBackground panel.background terminal.background peekViewEditor.background "
                      "peekViewResult.background peekViewTitle.background editorStickyScroll.background "
                      "diffEditor.unchangedRegionBackground"),
        (c["container"], "textBlockQuote.background textCodeBlock.background welcomePage.tileBackground "
                        "editorStickyScrollHover.background"),
        # floating: menus, pickers, dialogs, hovers, toasts
        (c["container_high"], "menu.background quickInput.background editorWidget.background editorHoverWidget.background "
                             "editorSuggestWidget.background notifications.background "
                             "notificationCenterHeader.background dropdown.listBackground debugToolBar.background"),
        (c["container_highest"], "badge.background textPreformat.background button.secondaryHoverBackground "
                                "keybindingLabel.background"),
        # fields
        (c["container"], "input.background dropdown.background checkbox.background settings.dropdownBackground "
                               "settings.textInputBackground settings.numberInputBackground settings.checkboxBackground "
                               "button.secondaryBackground"),
        (c["on_surface"], "foreground editor.foreground icon.foreground titleBar.activeForeground activityBar.foreground "
                         "sideBar.foreground sideBarTitle.foreground sideBarSectionHeader.foreground menu.foreground "
                         "tab.activeForeground tab.selectedForeground statusBar.foreground statusBar.noFolderForeground "
                         "statusBarItem.hoverForeground panelTitle.activeForeground input.foreground "
                         "dropdown.foreground checkbox.foreground quickInput.foreground notifications.foreground "
                         "notificationCenterHeader.foreground keybindingLabel.foreground settings.headerForeground "
                         "badge.foreground button.secondaryForeground terminal.foreground textPreformat.foreground "
                         "editorLineNumber.activeForeground editorSuggestWidget.foreground list.hoverForeground "
                         "modernActivityBarItem.activeForeground modernActivityBarItem.hoverForeground"),
        (c["on_surface_variant"], "descriptionForeground titleBar.inactiveForeground activityBar.inactiveForeground "
                                 "tab.inactiveForeground panelTitle.inactiveForeground input.placeholderForeground "
                                 "pickerGroup.foreground breadcrumb.foreground"),
        (c["subtext"], "editorLineNumber.foreground"),
        (c["primary"], "focusBorder textLink.foreground textLink.activeForeground progressBar.background "
                      "button.background activityBarBadge.background statusBarItem.remoteBackground "
                      "panelTitle.activeBorder inputOption.activeBorder statusBar.focusBorder statusBarItem.focusBorder "
                      "statusBar.debuggingBackground editorCursor.foreground terminalCursor.foreground "
                      "list.highlightForeground editorSuggestWidget.highlightForeground "
                      "welcomePage.progress.foreground list.focusOutline list.focusAndSelectionOutline "
                      "chat.slashCommandForeground agentsChatInput.focusBorder editorGutter.modifiedBackground "
                      "settings.modifiedItemIndicator"),
        (c["primary"] + "e6", "button.hoverBackground"),
        (c["on_primary"], "button.foreground activityBarBadge.foreground statusBarItem.remoteForeground "
                         "statusBar.debuggingForeground"),
        # selection = the tonal pair used by Settings, GTK and Qt
        (c["secondary_container"], "list.activeSelectionBackground menu.selectionBackground "
                                  "quickInputList.focusBackground editorSuggestWidget.selectedBackground "
                                  "inputOption.activeBackground chat.slashCommandBackground list.focusBackground"),
        (c["on_secondary_container"], "list.activeSelectionForeground list.activeSelectionIconForeground "
                                     "menu.selectionForeground quickInputList.focusForeground "
                                     "quickInputList.focusIconForeground editorSuggestWidget.selectedForeground "
                                     "editorSuggestWidget.selectedIconForeground inputOption.activeForeground "
                                     "list.focusForeground quickInputList.focusHighlightForeground "
                                     "list.focusHighlightForeground editorSuggestWidget.focusHighlightForeground"),
        (c["primary"] + "47", "editor.selectionBackground terminal.selectionBackground selection.background"),
        (c["primary"] + "24", "editor.inactiveSelectionBackground editor.selectionHighlightBackground "
                             "terminal.inactiveSelectionBackground notebook.selectedCellBackground "
                             "editor.wordHighlightBackground editor.wordHighlightStrongBackground"),
        (hover, "list.hoverBackground toolbar.hoverBackground statusBarItem.hoverBackground "
               "modernActivityBarItem.hoverBackground statusBarItem.compactHoverBackground "
               "statusBarItem.prominentBackground editor.lineHighlightBackground"),
        (active, "list.inactiveSelectionBackground tab.selectedBackground actionBar.toggledBackground "
                "activityBar.activeBackground modernActivityBarItem.activeBackground list.dropBackground "
                "toolbar.activeBackground editorIndentGuide.background1 scrollbarSlider.background"),
        (c["on_surface"] + "40", "editorIndentGuide.activeBackground1 scrollbarSlider.hoverBackground "
                                "scrollbarSlider.activeBackground"),
        (line, "activityBar.border sideBar.border sideBarSectionHeader.border statusBar.border titleBar.border "
              "panel.border panelInput.border editorGroup.border editorGroupHeader.tabsBorder tab.border "
              "tab.lastPinnedBorder menu.border menu.separatorBackground widget.border editorHoverWidget.border "
              "editorWidget.border editorSuggestWidget.border pickerGroup.border notifications.border "
              "notificationCenter.border notificationToast.border input.border dropdown.border checkbox.border "
              "settings.dropdownBorder settings.textInputBorder settings.numberInputBorder searchEditor.textInputBorder "
              "surface.border modernActivityBar.border agentsPanel.border agentsChatInput.border "
              "agentsNewSessionButton.border notebook.cellBorderColor textBlockQuote.border textSeparator.foreground "
              "editorOverviewRuler.border"),
        # no accent bars on the side of icons or on top of tabs: the tonal fill marks the active one
        (clear, "activityBar.activeBorder tab.activeBorder tab.activeBorderTop tab.selectedBorderTop "
               "tab.unfocusedActiveBorder tab.unfocusedActiveBorderTop terminal.tab.activeBorder button.border "
               "widget.shadow scrollbar.shadow editor.lineHighlightBorder"),
        (c["error"], "errorForeground list.errorForeground editorError.foreground"),
    ]
    return {k: v for v, ks in keys for k in ks.split()}


def write(path, text, in_place=False):
    """Atomic write, skipped when unchanged. in_place keeps the inode: VS Code's theme watcher follows the inode."""
    try:
        if open(path, encoding="utf-8").read() == text:
            return False
    except FileNotFoundError:
        in_place = False
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if in_place:
        with open(path, "r+", encoding="utf-8") as f:
            f.write(text); f.truncate(); f.flush(); os.fsync(f.fileno())
        return True
    fd, tmp = tempfile.mkstemp(prefix="." + os.path.basename(path) + ".", dir=os.path.dirname(path))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text); f.flush(); os.fsync(f.fileno())
        os.chmod(tmp, 0o644)
        os.replace(tmp, path)
    except BaseException:       # a full disk
        os.unlink(tmp)
        raise
    return True


def registered(base):
    try:
        return EXT_ID in open(os.path.join(base, "extensions.json"), encoding="utf-8").read()
    except FileNotFoundError:
        return False


def register(base, version):
    """VS Code only loads extensions listed in extensions.json"""
    reg, loc = os.path.join(base, "extensions.json"), os.path.join(base, NAME)
    try:
        items = json.load(open(reg, encoding="utf-8"))
    except FileNotFoundError:
        items = []
    items = [i for i in items if i.get("identifier", {}).get("id") != EXT_ID]
    items.append({"identifier": {"id": EXT_ID}, "version": version, "relativeLocation": NAME,
                  "location": {"$mid": 1, "fsPath": loc, "external": "file://" + loc, "path": loc, "scheme": "file"}})
    write(reg, json.dumps(items))


def main():
    themes = {}
    for mode in ("dark", "light"):
        t = json.load(open(os.path.join(HERE, "vscode", mode + ".json"), encoding="utf-8"))
        t["colors"].update(ui(tokens(mode)))
        themes[mode] = json.dumps(dict(name="NexusOS " + mode.title(), type=mode, semanticHighlighting=True, **t), indent=1)
    version = "1.0.%d" % zlib.crc32("".join(themes.values()).encode())
    package = json.dumps({
        "name": NAME, "displayName": "NexusOS", "description": "Follows the NexusOS palette", "publisher": "local",
        "version": version, "engines": {"vscode": "^1.70.0"}, "categories": ["Themes"],
        "contributes": {"themes": [{"label": "NexusOS " + m.title(), "uiTheme": u, "_watch": True,
                                    "path": "./themes/nexusos-%s.json" % m} for m, u in (("dark", "vs-dark"), ("light", "vs"))]}},
        indent=1)
    for e in EDITORS:
        base = os.path.join(HOME, e, "extensions")
        if not os.path.isdir(base):
            continue
        try:
            update(base, themes, package, version)
        except (OSError, ValueError, AttributeError) as e:     # one damaged extensions.json: the other editors still follow
            print("nexus-vscode: %s: %s" % (base, e), file=sys.stderr)


def update(base, themes, package, version):
    ch = [write(os.path.join(base, NAME, "themes/nexusos-%s.json" % m), t, in_place=True) for m, t in themes.items()]
    if any(ch) | write(os.path.join(base, NAME, "package.json"), package) | (not registered(base)):
        register(base, version)
        print("NexusOS VS Code themes:", os.path.join(base, NAME))


if __name__ == "__main__":
    sys.exit(main())
