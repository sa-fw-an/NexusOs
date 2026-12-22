pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import Quickshell

/**
 * - Eases fuzzy searching for applications by name
 * - Guesses icon name for window class name
 */
Singleton {
    id: root
    property bool sloppySearch: Config.options?.search.sloppy ?? false
    property real scoreThreshold: 0.2
    property var substitutions: ({
        "code-url-handler": "visual-studio-code",
        "Code": "visual-studio-code",
        "gnome-tweaks": "org.gnome.tweaks",
        "pavucontrol-qt": "pavucontrol",
        "wps": "wps-office2019-kprometheus",
        "wpsoffice": "wps-office2019-kprometheus",
        "footclient": "foot",
    })
    property var regexSubstitutions: [
        {
            "regex": /^steam_app_(\d+)$/,
            "replace": "steam_icon_$1"
        },
        {
            "regex": /Minecraft.*/,
            "replace": "minecraft"
        },
        {
            "regex": /.*polkit.*/,
            "replace": "system-lock-screen"
        },
        {
            "regex": /gcr.prompter/,
            "replace": "system-lock-screen"
        }
    ]

    // Deduped list to fix double icons.
    // NexusOS (end-4/dots-hyprland#3508, see CREDITS.md): O(n) dedup with a Set (was O(n^2) findIndex),
    // and fuzzy preparation is lazy: built on the first search after `list` changes, not eagerly on
    // every DesktopEntries rescan.
    readonly property list<DesktopEntry> list: {
        const seen = new Set();
        return Array.from(DesktopEntries.applications.values).filter(app => {
            if (seen.has(app.id)) return false;
            seen.add(app.id);
            return true;
        });
    }
    // generation counter: a list<> property returns a fresh wrapper on every read, so identity can't be used
    property int _gen: 0
    onListChanged: root._gen++
    // caches are plain fields of one object (mutating them notifies nothing, so filling them from
    // inside a binding can't re-trigger it); they are tied to `_gen`
    readonly property var _c: ({ preppedFor: null, names: [], icons: [], iconFor: null, icon: ({}) })
    function _prep() {
        const g = root._gen;
        if (root._c.preppedFor === g) return;
        const l = root.list;
        root._c.names = l.map(a => ({ name: Fuzzy.prepare(`${a.name} `), entry: a }));
        root._c.icons = l.map(a => ({ name: Fuzzy.prepare(`${a.icon} `), entry: a }));
        root._c.preppedFor = g;
    }
    function getPreppedNames() { root._prep(); return root._c.names; }
    function getPreppedIcons() { root._prep(); return root._c.icons; }

    function fuzzyQuery(search: string): var {
        if (root.sloppySearch) {
            const results = list.map(obj => ({
                entry: obj,
                score: Levendist.computeScore(obj.name.toLowerCase(), search.toLowerCase())
            })).filter(item => item.score > root.scoreThreshold)
                .sort((a, b) => b.score - a.score)
            return results
                .map(item => item.entry)
        }

        return Fuzzy.go(search, root.getPreppedNames(), {
            all: true,
            key: "name"
        }).map(r => {
            return r.obj.entry
        });
    }

    function iconExists(iconName) {
        if (!iconName || iconName.length == 0) return false;
        return (Quickshell.iconPath(iconName, true).length > 0) 
            && !iconName.includes("image-missing");
    }

    function getReverseDomainNameAppName(str) {
        return str.split('.').slice(-1)[0]
    }

    function getKebabNormalizedAppName(str) {
        return str.toLowerCase().replace(/\s+/g, "-");
    }

    function getUndescoreToKebabAppName(str) {
        return str.toLowerCase().replace(/_/g, "-");
    }

    // NexusOS: guessIcon is called from bindings in every dock/bar/overview item: memoize per class
    // name until the app list changes (the fuzzy fallbacks below are O(n) each)
    function guessIcon(str) {
        if (!str || str.length == 0) return "image-missing";
        const g = root._gen; // dependency: callers re-evaluate when the app list changes
        if (root._c.iconFor !== g) { root._c.icon = {}; root._c.iconFor = g; }
        const cached = root._c.icon[str];
        if (cached !== undefined) return cached;
        const guess = root._guessIcon(str);
        root._c.icon[str] = guess;
        return guess;
    }
    function _guessIcon(str) {

        // Quickshell's desktop entry lookup
        const entry = DesktopEntries.byId(str);
        if (entry) return entry.icon;

        // Normal substitutions
        if (substitutions[str]) return substitutions[str];
        if (substitutions[str.toLowerCase()]) return substitutions[str.toLowerCase()];

        // Regex substitutions
        for (let i = 0; i < regexSubstitutions.length; i++) {
            const substitution = regexSubstitutions[i];
            const replacedName = str.replace(
                substitution.regex,
                substitution.replace,
            );
            if (replacedName != str) return replacedName;
        }

        // Icon exists -> return as is
        if (iconExists(str)) return str;


        // Simple guesses
        const lowercased = str.toLowerCase();
        if (iconExists(lowercased)) return lowercased;

        const reverseDomainNameAppName = getReverseDomainNameAppName(str);
        if (iconExists(reverseDomainNameAppName)) return reverseDomainNameAppName;

        const lowercasedDomainNameAppName = reverseDomainNameAppName.toLowerCase();
        if (iconExists(lowercasedDomainNameAppName)) return lowercasedDomainNameAppName;

        const kebabNormalizedGuess = getKebabNormalizedAppName(str);
        if (iconExists(kebabNormalizedGuess)) return kebabNormalizedGuess;

        const undescoreToKebabGuess = getUndescoreToKebabAppName(str);
        if (iconExists(undescoreToKebabGuess)) return undescoreToKebabGuess;

        // Search in desktop entries
        const iconSearchResults = Fuzzy.go(str, root.getPreppedIcons(), {
            all: true,
            key: "name"
        }).map(r => {
            return r.obj.entry
        });
        if (iconSearchResults.length > 0) {
            const guess = iconSearchResults[0].icon
            if (iconExists(guess)) return guess;
        }

        const nameSearchResults = root.fuzzyQuery(str);
        if (nameSearchResults.length > 0) {
            const guess = nameSearchResults[0].icon
            if (iconExists(guess)) return guess;
        }

        // Quickshell's desktop entry lookup
        const heuristicEntry = DesktopEntries.heuristicLookup(str);
        if (heuristicEntry) return heuristicEntry.icon;

        // Give up
        return "application-x-executable";
    }
}
