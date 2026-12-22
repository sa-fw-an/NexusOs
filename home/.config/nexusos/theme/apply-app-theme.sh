#!/usr/bin/env bash
# NexusOS app theming hook. Called by quickshell/nexus/scripts/colors/switchwall.sh (post_process) after
# matugen has regenerated the colours and kde-material-you-colors has rewritten kdeglobals.
#   - GTK 3/4: matugen already wrote ~/.config/gtk-{3,4}.0/gtk.css (colours) which @import nexus.css (design)
#   - folder icons: NexusOS icon theme tinted from the palette      (nexus-icons.py)
#   - Qt: qt6ct NexusOS colour scheme + kdeglobals, aligned with the GTK layer (nexus-qt.py)
#   - Brave: managed policy BrowserThemeColor = background, BrowserColorScheme = device
D="$(dirname "$(readlink -f "$0")")"
python3 "$D/nexus-icons.py" || true
python3 "$D/nexus-qt.py" || true
"$D/nexus-brave.sh" || true
