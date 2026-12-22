# nexus-rdp: design

Target: native RDP host for NexusOS (Arch, Hyprland 0.57.2 Lua config, i7-8550U / UHD 620).
Must work lid-closed, on the lock screen, with 1–2 client monitors mapped to on-demand Hyprland headless outputs.
The goal is feature parity with Windows' own RDP host, where Hyprland allows it.

## 1. Facts verified on the laptop (2026-12-09)

| Item | Result |
|---|---|
| Hyprland globals (from the binary) | `zwlr_screencopy_manager_v1`, `ext_image_copy_capture_manager_v1` (+ cursor session), `ext_output_image_capture_source_manager_v1`, `zwlr_virtual_pointer_manager_v1`, `zwp_virtual_keyboard_manager_v1`, `ext_data_control_manager_v1` + `zwlr_data_control_manager_v1`, `ext_session_lock_v1`, `zwp_linux_dmabuf_v1`, `hyprland_lock_notifier_v1` |
| Headless outputs | `hyprctl output create headless RDPTEST` → `hyprctl eval 'hl.monitor({output="RDPTEST",mode="1280x720@60",position="auto-right",scale=1})'` → `grim -o RDPTEST` gave a 1280x720 PNG → `hyprctl output remove`. All four steps work. |
| `ecosystem.enforce_permissions` | false, so screencopy needs no permission prompt |
| FreeRDP | extra/freerdp 3.33.1 installed. `libfreerdp-server3` exports server contexts for rdpgfx, cliprdr, rdpsnd, audin, disp, rdpei, rdpdr and ainput. `libfreerdp3` exports `avc420/444_compress`, planar, progressive and `freerdp_image_copy`. Headers are in `/usr/include/freerdp3/freerdp/server/`. |
| VAAPI | iHD 26.3.5: H264 Main/High/CB with EncSlice **and EncSliceLP** (low-power VDEnc), plus HEVC encode |
| Toolchain | gcc, clang, meson, ninja, cmake. No Rust installed. |
| Audio | pipewire 1.6.12 + pipewire-pulse |
| PAM | headers present |

| Lock screen (verified in the prototype) | The NexusOS Quickshell lock **does** put its lock surface on a hot-plugged headless output, and ext-image-copy-capture captures it. Virtual-keyboard input reaches the password field: `wtype` typed 3 masked chars, then erased them. Risk R2 is resolved. |
| Security decision (user) | NLA with a separate RDP credential, initially the same as the login password. Only the NT hash is stored, in `~/.config/nexus-rdp/sam` (0600), written by `nexus-rdp-passwd`. TLS+PAM (`/etc/pam.d/nexus-rdp`, pam_unix only) stays as a fallback for non-NLA clients. |

## 2. Existing options

| Option | How it works | Verdict for Hyprland |
|---|---|---|
| gnome-remote-desktop | Uses mutter's private RemoteDesktop/ScreenCast D-Bus API + PipeWire. Very complete: GFX/AVC, clipboard incl. files, audio, multi-monitor, headless sessions. | **Needs mutter.** Unusable, but its architecture is the reference to copy. |
| KRDP (KDE) | FreeRDP 3 server + kpipewire + portal/KWin. | KWin-only in practice. Same blueprint. |
| weston `--backend=rdp` | Weston itself is the RDP server, with its own seat. | Hyprland can't be nested and shared that way. No. |
| FreeRDP shadow server (`freerdp-shadow-cli3`) | Pluggable subsystems: X11, macOS, Windows, and (3.34+) a mutter Wayland one. GFX AVC420/444 + progressive via FreeRDP's software encoder, NLA via a SAM file, multiple clients on one framebuffer. | No wlroots/Hyprland subsystem. A custom subsystem is possible, but it would inherit a single-framebuffer model, software H.264, no CLIPRDR files, and no DISP/monitor creation. Worth mining for code (shadow_client.c), not worth building on. |
| xrdp | X11 sessions (Xorg/xorgxrdp), not the running Wayland session. | No. |
| **hypr-rdp** (MuNeNICK, Rust + IronRDP, AUR `hypr-rdp`) | Hyprland-specific. Headless output sized to the client, wlr/ext capture, VA-API AVC420 (AVC444 experimental, software only), clipboard text/image/files, PipeWire audio out, PAM (TLS without NLA), virtual kbd/ptr. | Closest existing match. No mic or multi-monitor documented, no lock-screen story, PAM mode is TLS-only and one client at a time. **Use as a feature/behaviour reference and a quick fallback**, not as the base: the IronRDP server side lacks mature AUDIN/RDPEI/RDPDR/DISP. |
| lamco-rdp-server (Rust, IronRDP) | Portal or wlroots backend; EGFX AVC420/444, VA-API, clipboard + files, multi-monitor, PAM. | Young (1.4.x), audio unclear. Reference only. |
| wayvnc | VNC for wlroots. | Not RDP. Its capture and input code is a good reference. |
| Sunshine/Moonlight | NVENC/VAAPI game streaming. Lowest latency in this list (around 10–20 ms on LAN), 60–120 fps, gamepad. Works on wlroots via wlr-screencopy/KMS. | Not RDP, so no mstsc. No clipboard, no file transfer, no mic, no dynamic resize, no NLA. Keep as an optional "gaming mode", not the main server. |

**Conclusion:** none covers the whole list (mstsc + Mac/iOS client, mic, files, 2 monitors, lock screen, NLA).
Build a custom server on the FreeRDP 3 server API, as g-r-d and KRDP do.
Take Hyprland-specific tricks from hypr-rdp and wayvnc.

## 3. Language: C (C17), meson

- FreeRDP's server API is C callbacks plus winpr handles (`WaitForMultipleObjects`). Every channel (rdpgfx, cliprdr, rdpsnd, audin, disp, rdpei, rdpdr) is a C struct of function pointers. Writing them in C avoids hundreds of unsafe FFI shims; Rust would need bindgen over macro-heavy headers and unsafe callback trampolines everywhere.
- Wayland client code (wayland-scanner), libva/ffmpeg, pipewire and PAM are all C.
- g-r-d, KRDP, weston-rdp and FreeRDP's shadow server are all C/C++, so code can be lifted directly. The incoming "refined Fedora RDP code" is most likely FreeRDP/g-r-d-style C as well (if it is Rust/IronRDP, its *modules* — capture, input, clipboard logic — still map 1:1 onto the module boundaries below).
- Mitigation for C's risks: small modules, ASan builds in CI-like test runs, and a narrow attack surface (TLS+NLA before any channel parsing, which FreeRDP does).

## 4. Architecture

```
                  +--------------------- nexus-rdpd (user service, in the Hyprland session) ---------------------+
 RDP client <-TLS-> listener (freerdp_listener, :3389, LAN bind)                                                 |
   mstsc / MS RD    |  session.c   one shared "desktop session"; N peers attach (multi-client = same session)     |
   (Mac/iOS/Andr)   |  peer.c      per-connection: settings, NLA, activation, input callbacks, channel lifecycle |
                    |   ├─ gfx.c        RDPGFX caps (v10.7..8), surfaces per monitor, frame ack/flow control      |
                    |   ├─ disp.c       DISP monitor layout -> outputs.c resize/create                             |
                    |   ├─ clip.c       CLIPRDR <-> clipboard_wl.c (text, image/PNG<->DIB, files via FileContents)  |
                    |   ├─ audio.c      RDPSND (PCM/Opus) <- pipewire sink-monitor; AUDIN -> pipewire source        |
                    |   ├─ touch.c      RDPEI -> zwp/wlr touch (Hyprland has no virtual-touch: fall back to ptr)    |
                    |   ├─ cursor.c     pointer channel (cached color/large pointers) <- ext cursor session         |
                    |   └─ drive.c      RDPDR drive redirection -> FUSE mount ~/RDP-Drives (later)                 |
                    |  backend (compositor-specific, swappable):                                                   |
                    |   ├─ capture_wl.c   ext-image-copy-capture (damage, dmabuf) | fallback wlr-screencopy        |
                    |   ├─ input_wl.c     zwlr_virtual_pointer + zwp_virtual_keyboard (xkb keymap from client)    |
                    |   ├─ clipboard_wl.c ext-data-control (fallback wlr-data-control)                             |
                    |   └─ outputs_hypr.c hyprctl IPC: create/resize/remove headless, move workspaces, lid state   |
                    |  encoder:                                                                                    |
                    |   ├─ enc_vaapi.c    dmabuf -> VA surface (zero copy) -> VPP BGRX->NV12 -> H.264 LP CQP/CBR    |
                    |   ├─ enc_avc444.c   two NV12 streams (luma+chroma split, AVC444v2) for text sharpness         |
                    |   └─ enc_sw.c       FreeRDP progressive/planar for static text tiles + fallback             |
                    +------------------------------------------------------------------------------------------------+
```

Module boundaries are C headers (`capture.h`, `input.h`, `encoder.h`, `clipboard.h`, `outputs.h`, `audio.h`).
Fedora code merges by swapping or adding an implementation behind the same header. For example, a portal/PipeWire capture becomes another `capture_*.c`, and a better encoder becomes another `enc_*.c`.

### 4.1 Capture
- **Primary: `ext_image_copy_capture_v1`** on an `ext_output_image_capture_source`. The compositor answers `capture` only when there is damage, and reports damage rects, so an idle desktop costs 0 fps and 0 CPU. It also advertises dmabuf formats and modifiers: allocate a GBM BO (LINEAR or a VA-importable modifier) and import it into VAAPI with `vaCreateSurfaces(VA_SURFACE_ATTRIB_MEM_TYPE_DRM_PRIME_2)`. Nothing goes through the CPU.
- Fallback: `zwlr_screencopy_v1` `copy_with_damage` (shm or dmabuf).
- Cursor: `ext_image_copy_capture_cursor_session` gives the cursor bitmap and hotspot, sent to the client as a native RDP pointer (no cursor baked into the video, so it feels local).
- Frame pacing: a headless output repaints on its own 60 Hz timer only when something changes. Run one capture session per output and never queue more than 1 frame (drop the stale one).

### 4.2 Encode (UHD 620)
- VAAPI H.264 **EncSliceLP** (VDEnc low-power): about 2–4 ms per 1080p frame. Settings: Constrained High, no B-frames, infinite GOP with an IDR on demand (client refresh / new peer), and CBR/VBR with a cap of about 15–25 Mbit LAN. Slices let the first macroblocks go out early.
- Damage-region encoding: H.264 always encodes the full frame, but the AVC420 metablock lists only damaged rects, and skip-MBs make unchanged areas nearly free.
- **AVC444v2** for sharp text: encode the luma+chroma split as 2 NV12 streams (the VPP produces both; same approach as g-r-d). The cost is about 2x encode time, so switch it per frame: use AVC444 when the content is static or text-heavy, and AVC420 at 60 fps while the frame-change rate is high (video). Simpler alternative: progressive codec (RemoteFX progressive, CPU) for static tiles + AVC420 for motion regions.
- Flow control: count frames in flight via RDPGFX FrameAcknowledge (cap 2–3). If the client lags, skip capture rather than queueing. Latency beats completeness.

### 4.3 Input
- `zwp_virtual_keyboard_v1` with an XKB keymap built from the client's `KeyboardLayout` (LCID → xkb layout/variant table, e.g. 0x409→us, 0x809→gb, 0x407→de). RDP sends scancodes, so it's scancode → evdev keycode (`freerdp_keyboard_get_x11_keycode_from_rdp_scancode` - 8 / evdev table).
- Unicode input events (mobile soft keyboards): temporarily remap a spare keycode to the keysym (the wtype trick) and press it.
- Pointer: `zwlr_virtual_pointer_v1.motion_absolute` scaled to the output's extent (bound **to the specific headless output** via `create_virtual_pointer_with_output`, so 2 monitors map correctly). Buttons 1-5, horizontal and vertical wheel (axis_discrete/value120).
- Touch: Hyprland has no virtual-touch protocol. Map RDPEI contact 0 to pointer events (tap = click, 2-finger scroll = axis) as a first step. Real multitouch would need a uinput device (`/dev/uinput`, needs a udev rule plus a Hyprland touch-device → output mapping).
- Lock-screen input: virtual keyboard events go to the focused surface, and under `ext_session_lock` that is the lock surface. **Must be verified** (risk R2).

### 4.4 Clipboard (CLIPRDR)
- `ext_data_control_v1`, which works without focus and on a headless setup.
- text: `text/plain;charset=utf-8` ↔ CF_UNICODETEXT. HTML ↔ "HTML Format".
- images: `image/png` ↔ CF_DIB/CF_DIBV5 (convert with libpng or FreeRDP's `freerdp_image_copy` + BMP headers).
- files, client→server: FileGroupDescriptorW → FileContents streaming into a FUSE mount, so they are lazy like Windows. MVP: copy into `~/Downloads/RDP/` and offer `text/uri-list` + `x-special/gnome-copied-files`.
- files, server→client: `text/uri-list` → FileGroupDescriptorW, serving FileContents ranges from disk.
- Delayed rendering both ways: only format lists cross the wire until the other side pastes.

### 4.5 Audio
- Out: a PipeWire stream recording the default sink's monitor (`stream.capture.sink=true`), 48 kHz s16 stereo, sent as RDPSND with Opus if the client supports it (Windows 10+ does), else PCM. 10–20 ms packets. Optional: create a dedicated null sink "RDP" and make it the default while a client is connected, so the laptop speakers stay silent.
- Mic: AUDIN (PCM 48k/44.1k) → a PipeWire `Audio/Source` virtual node "RDP Microphone", made the default source while connected.

### 4.6 Monitors and lid
- On connect, read the client monitor layout (`MonitorDefArray` / DISP) and create `RDP-1` (and `RDP-2`) with `hyprctl output create headless`. Set the mode, position and scale with `hyprctl eval 'hl.monitor{...}'`; scale comes from the client's DesktopScaleFactor.
- One GFX surface per monitor, mapped via `MapSurfaceToOutput` at the client's monitor origin.
- DISP resize: debounce for 150 ms, apply the new mode, then `ResetGraphics` + recreate the surfaces.
- eDP-1 off or lid closed: `hl.dispatch` moves workspaces from eDP-1 to RDP-1 on connect and back on disconnect. Optionally disable eDP-1 while connected, so windows can't land on an invisible panel.
- On disconnect, the outputs stay for a 60 s grace period (reconnect = session persistence: same outputs, same windows), then get removed.

### 4.7 Lock screen
- The NexusOS lock (Quickshell `WlSessionLock`) creates a lock surface for every output, including headless outputs created later. ext-image-copy-capture of a locked output shows the lock surface (Hyprland renders the lock UI as monitor content). Typing the password via the virtual keyboard unlocks.
- Risks: (a) Quickshell must create a surface on a hot-plugged output; (b) Hyprland may blank screencopy while locked. Mitigation for (b): Hyprland exposes `hyprland_lock_notifier_v1`, so the server can show a "Locked" placeholder and still forward input.
- Also: connecting while locked does **not** auto-unlock (NLA proves the user, but leave the lock UX intact; optional setting "unlock on NLA success" via `loginctl unlock-session`).

### 4.8 Security
- TLS with a self-signed cert generated on first run (`~/.config/nexus-rdp/tls.{crt,key}`, RSA-2048, so it stays compatible with old clients).
- **NLA cannot check the Unix password via PAM.** CredSSP/NTLM needs the server to know the NT hash, and Kerberos isn't available. So there are two modes:
  1. **NLA (default, what mstsc and the MS apps prefer):** a dedicated RDP credential stored as an NT hash in a SAM file (`~/.config/nexus-rdp/sam`, 0600), set from Settings → Sharing. This is what g-r-d and KRDP do. The user can set it to the same password as their login.
  2. **TLS + PAM:** the client sends the password in the logon packet after TLS. The server verifies it with PAM (`login` service) before showing anything. mstsc needs `enablecredsspsupport:i:0` in the .rdp file.
- Bind to the LAN only: listen on 0.0.0.0, but reject peers outside RFC1918/link-local unless configured. Optional nftables rule. Use auth-failure rate limiting (faillock-style backoff).

## 5. Latency budget (LAN)

The "<1 ms" figure is the **network RTT only** (Wi-Fi MLO here, roughly 1–4 ms; wired <1 ms). Glass-to-glass:

| Stage | Typical | Notes |
|---|---|---|
| Input event → server (½ RTT) | 0.5–2 ms | |
| Inject → app redraw → compositor frame | 0–16.7 ms (avg ~8) | Waits for the headless output's next 60 Hz repaint |
| Capture (dmabuf, GPU blit) | 0.3–1 ms | shm path: +3–5 ms memcpy |
| RGB→NV12 VPP + H.264 LP encode, 1080p | 3–6 ms | AVC444 ≈ ×2 |
| Send (TLS, ~50–150 KB frame) | 1–3 ms | Wi-Fi throughput-bound |
| Client decode (HW) | 1–5 ms | mstsc HW decode; the iOS app is fast |
| Client present (vsync) | 0–16.7 ms (avg ~8) | Out of our control |
| **Total** | **~15–35 ms, typical ~20 ms** | Moving the mouse feels instant because the client draws the cursor locally (pointer channel) |

## 6. Phases and effort (rough, focused work)

| Phase | Content | Effort |
|---|---|---|
| P0 prototype | listener, TLS, 1 headless output, shm capture, VAAPI AVC420, kbd/mouse, measure | 1–2 days |
| P1 | dmabuf zero-copy, damage rects, flow control, cursor channel, NLA+SAM / PAM | 2–3 days |
| P2 | CLIPRDR text/image, then files both ways | 3–4 days |
| P3 | RDPSND + AUDIN via PipeWire | 2 days |
| P4 | DISP dynamic resize + 2 monitors + workspace moves + reconnect grace | 2–3 days |
| P5 | Lock-screen validation and fixes, Unicode input, RDPEI touch | 1–2 days |
| P6 | AVC444v2 / progressive for text, adaptive bitrate | 2–3 days |
| P7 | systemd user unit, Settings → Sharing toggle (QML), drive redirection (RDPDR+FUSE) | 2–3 days |

## 7. Risks
- R1: FreeRDP server API churn between 3.x releases (Arch updates fast). Pin the API we use and rebuild on update. Test with the `sdl-freerdp3` client on every update.
- R2: lock-screen capture and input behaviour in Hyprland 0.57 (see 4.7). Test early.
- R3: mstsc AVC444 quirks (needs exact luma/chroma layout). g-r-d's `grd-rdp-gfx` is the reference.
- R4: no virtual-touch protocol in Hyprland, so true multitouch requires uinput.
- R5: iHD LP-encoder rate control is coarse on Gen9.5 (CQP is reliable, CBR less so). Tune or use EncSlice (non-LP).
- R6: a headless output repaints only on damage: the first frame after connect must force a repaint (move the cursor, or use `hl.dispatch` to damage).
- R7: Wi-Fi jitter dominates latency. Recommend Ethernet when the laptop is docked.
