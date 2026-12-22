#!/bin/bash
# Install nexus-rdp for the current user (no root): binaries to ~/.local/bin and the
# systemd user unit. Does NOT enable it: Settings -> Sharing -> Remote desktop does that
# (or: systemctl --user enable --now nexus-rdp).
set -e
cd "$(dirname "$0")/.."
meson configure build -Dprefix="$HOME/.local" >/dev/null
ninja -C build install >/dev/null
mkdir -p ~/.config/systemd/user
install -m644 dist/nexus-rdp.service ~/.config/systemd/user/nexus-rdp.service
systemctl --user daemon-reload
echo "installed: $(command -v nexus-rdpd || echo ~/.local/bin/nexus-rdpd)"
[ -s ~/.config/nexus-rdp/sam ] || echo "no remote desktop password yet: run nexus-rdp-passwd"
