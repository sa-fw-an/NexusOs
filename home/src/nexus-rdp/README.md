# nexus-rdp

Remote desktop (RDP) server for Hyprland, written in C on FreeRDP 3. Optional: the desktop works without it.
Each monitor of the client becomes a virtual Hyprland output (RDP-1, RDP-2), with sound, microphone, camera, clipboard and touch.

Needs: Hyprland, freerdp 3, wayland-protocols, ffmpeg, libva, pipewire, libxkbcommon, libxcursor, pam, meson, ninja.

    meson setup build && ninja -C build
    tools/install-user.sh          # copies to ~/.local/bin and adds the user service, does not start it
    nexus-rdp-passwd               # set the remote desktop password
    systemctl --user enable --now nexus-rdp

The service starts through `nexus-late-start` (in `~/.local/bin` of NexusOS). It accepts NLA clients only.
It listens on port 3389 on all addresses but accepts only clients of the local network (`--allow-wan` lifts that; `-b 127.0.0.1` limits it to a tunnel).
Settings that can change while it runs are in `~/.config/nexus-rdp/runtime.conf`; send `HUP` to reload.
Design: `docs/DESIGN.md`.

## Camera (optional)

The client's camera appears here as "Remote Desktop Camera", next to the built-in one. It is switched on only while an app reads it.
That needs the kernel module v4l2loopback (Arch: `v4l2loopback-dkms`, the headers of your kernel, `v4l-utils`). Without it everything else works.

    sudo install -Dm644 dist/camera/nexus-rdp-camera.modprobe.conf /etc/modprobe.d/nexus-rdp-camera.conf
    sudo install -Dm644 dist/camera/nexus-rdp-camera.modules-load.conf /etc/modules-load.d/nexus-rdp-camera.conf
    sudo install -Dm644 dist/camera/59-nexus-rdp-camera.rules /etc/udev/rules.d/59-nexus-rdp-camera.rules
    sudo udevadm control --reload && sudo modprobe v4l2loopback

On Windows: Remote Desktop Connection, Show Options, Local Resources, More, Video capture devices; or `camerastoredirect:s:*` in the .rdp file.
`--no-camera` turns it off.
