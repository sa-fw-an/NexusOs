#!/usr/bin/env python3
"""Per-setting search index for NexusOS Settings.
Adapted from DankMaterialShell quickshell/translations/extract_settings_index.py (MIT): one entry per
setting row with its page, group, description and search keywords (abbreviations / synonyms).
Run from the nexus root:  python3 scripts/settings/extract_settings_index.py
Writes modules/settings/settings_search_index.json (read by SettingsApp.qml's sidebar search)."""
import json, os, re, sys

ROOT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), '..', '..'))
SET = os.path.join(ROOT, 'modules', 'settings')
ROW_TYPES = {'SettingsRow', 'SettingsSwitchRow', 'SettingsSliderRow', 'CfgSwitch', 'PageSwitch', 'CfgSlider', 'CfgCombo',
             'CfgSegmented', 'CfgText'}
GROUP_TYPES = {'SettingsGroup'}

# synonyms (subset of DMS ABBREVIATIONS, plus NexusOS terms)
ABBREVIATIONS = {
    "notifications": ["notif", "notifs", "alerts"], "notification": ["notif", "alert"],
    "do not disturb": ["dnd"], "keyboard shortcuts": ["keybinds", "hotkeys", "bindings", "keys"], "shortcut": ["keybind", "hotkey"],
    "wallpaper": ["background", "bg", "image", "picture"], "transparency": ["opacity", "alpha", "translucent", "transparent"],
    "hide": ["visible", "hidden", "autohide"], "animation": ["motion", "transition", "animate"], "motion": ["animation"],
    "font": ["typography", "text", "typeface"], "text": ["font"], "workspaces": ["workspace", "desktops", "virtual"],
    "desktops": ["workspaces", "workspace", "virtual"], "desktop": ["workspace"],
    "bluetooth": ["bt"], "wi-fi": ["wifi", "wireless", "network", "internet"], "network": ["internet", "connection"],
    "display": ["monitor", "screen", "output"], "screen": ["display", "monitor"], "brightness": ["bright", "dim", "backlight"],
    "volume": ["audio", "sound", "speaker", "loudness"], "battery": ["power", "charge", "charging"], "clock": ["time"],
    "date": ["calendar", "day"], "dock": ["taskbar"], "bar": ["panel", "taskbar", "topbar", "statusbar"],
    "theme": ["appearance", "look", "style", "colors", "colour"], "colour": ["color", "hue", "tint"], "color": ["colour", "hue", "tint"],
    "dark": ["night", "dark mode"], "light": ["day", "light mode"], "lock": ["lockscreen", "login", "security"],
    "power": ["shutdown", "reboot", "restart", "suspend", "sleep"], "idle": ["afk", "inactive", "timeout", "screensaver"],
    "evening": ["yellow", "warm", "orange", "sunset", "blue"],
    "night light": ["gamma", "blue light", "redshift", "warm"], "clipboard": ["copy", "paste", "history"],
    "screenshot": ["capture", "snip", "print screen"], "updates": ["upgrade", "packages"], "corner": ["corners", "rounded", "radius"],
    "mouse": ["pointer", "cursor"], "cursor": ["pointer", "mouse"], "touchpad": ["trackpad"], "keyboard": ["keys", "typing"],
    "caps lock": ["caps"], "proxy": ["http", "socks"], "password": ["passcode", "secret"], "fingerprint": ["finger", "biometric"],
    "remote desktop": ["rdp", "vnc"], "language": ["locale", "translation"], "microphone": ["mic", "input"],
    "large text": ["font size", "zoom", "bigger"], "reduce animation": ["reduce motion", "accessibility"],
}

STR = r'"((?:[^"\\\n]|\\.)*)"'
PROP = re.compile(r'\b(title|subtitle)\s*:\s*(?:Translation\.tr\(\s*)?' + STR)
# rows built from a list (Repeater { model: [{ label, sub }] } or a `property var xxxRows: [...]`)
LPROP = re.compile(r'\b(label|sub)\s*:\s*(?:Translation\.tr\(\s*)?' + STR)
ROWS_START = re.compile(r'property var \w*[Rr]ows\s*:\s*\[')
OPEN = re.compile(r'\b([A-Z][\w.]*)\s*\{')

def pages_map():
    src = open(os.path.join(SET, 'SettingsPages.qml')).read()
    out = {}
    for m in re.finditer(r'\{\s*name:\s*"([^"]+)"[^{}]*?component:\s*"([^"]+)"', src, re.S):
        out[m.group(2)] = m.group(1)
    return out

def scan(path):
    """yield (group_title, row_title, row_subtitle) for every row element"""
    stack = []  # entries: {type, props}
    rows = []
    rows_list = False  # inside `property var xxxRows: [`
    for raw in open(path, encoding='utf-8'):
        if ROWS_START.search(raw): rows_list = True
        elif rows_list and raw.strip() in (']', '];'): rows_list = False
        line = re.sub(r'(^|[^:"])//.*$', r'\1', raw)  # drop comments (not URLs inside strings)
        i = 0
        # walk the line: element openers, properties, braces in order
        events = []
        for m in OPEN.finditer(line): events.append((m.end() - 1, 'open', m.group(1)))
        for m in PROP.finditer(line): events.append((m.start(), 'prop', (m.group(1), m.group(2))))
        for m in LPROP.finditer(line): events.append((m.start(), 'prop', (m.group(1), m.group(2))))
        in_str = False
        for k, ch in enumerate(line):
            if ch == '"' and (k == 0 or line[k - 1] != '\\'): in_str = not in_str
            if in_str: continue
            if ch == '{' and not any(e[0] == k and e[1] == 'open' for e in events): events.append((k, 'open', '_'))
            if ch == '}': events.append((k, 'close', None))
        for _, kind, val in sorted(events, key=lambda e: e[0]):
            if kind == 'open': stack.append({'type': val, 'props': {}})
            elif kind == 'prop' and stack:
                stack[-1]['props'].setdefault(val[0], val[1].replace('\\"', '"'))
            elif kind == 'close' and stack:
                e = stack.pop()
                listed = e['type'] == '_' and e['props'].get('label') and (rows_list or (stack and stack[-1]['type'] == 'Repeater'))
                if listed:
                    group = next((s['props'].get('title', '') for s in reversed(stack) if s['type'] in GROUP_TYPES), '')
                    rows.append((group, e['props']['label'], e['props'].get('sub', '')))
                elif e['type'] in ROW_TYPES and e['props'].get('title'):
                    group = next((s['props'].get('title', '') for s in reversed(stack) if s['type'] in GROUP_TYPES), '')
                    rows.append((group, e['props']['title'], e['props'].get('subtitle', '')))
    return rows

def keywords(*texts):
    words = set()
    blob = ' '.join(texts).lower()
    for w in re.findall(r"[a-z][a-z0-9'-]+", blob):
        if len(w) > 2: words.add(w)
    for k, extra in ABBREVIATIONS.items():
        if k in blob: words.update(extra)
    return sorted(words)

# lines that only say how things are ("No startup apps", "Looking for apps…") are not settings: nobody looks for them
FILLER = re.compile(r"^(No |Looking for|Checking|Loading|Managed by|Hotspot on$|Arrangement changed|Started by|Or start from|This is not)|(aren't available|never run on their own|rebuild themselves)$")

def main():
    pm = pages_map()
    out = []
    for comp, page in pm.items():
        p = os.path.join(SET, comp)
        if not os.path.exists(p): continue
        for group, label, desc in scan(p):
            if FILLER.search(label): continue
            if '%' in label: continue  # a runtime-formatted title ("Reset to %1") can't match a row
            out.append({'page': page, 'group': group, 'label': label, 'description': desc,
                        'keywords': keywords(label, desc, group, page)})
    dst = os.path.join(SET, 'settings_search_index.json')
    with open(dst, 'w', encoding='utf-8') as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
        f.write('\n')
    print(f'{len(out)} settings from {len(pm)} pages -> {os.path.relpath(dst, ROOT)}')

if __name__ == '__main__':
    main()
