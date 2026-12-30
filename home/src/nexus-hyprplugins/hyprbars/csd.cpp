// NexusOS: does this window draw its own title bar? Hyprland answers "server side" to everybody and keeps what the
// client asked for only in two private protocol lists, so this file reads those lists. It never writes to them.
//   xdg-decoration, client side      -> own title bar, or none on purpose (Electron and Chromium with their own buttons,
//                                       frameless Qt). kitty with hide_window_decorations asks for this, too, and draws
//                                       nothing: custom/termbar.lua lists such apps
//   xdg-decoration, otherwise        -> ours
//   KDE server-decoration, client    -> own title bar (GTK 3 with a header bar)
//   KDE server-decoration, otherwise -> ours (GTK 3 and 4 without a header bar)
//   neither                          -> own title bar, as the xdg-decoration protocol says (GTK 4 with a header bar)
#define WLR_USE_UNSTABLE
#include <any>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/protocols/xdg-shell.hpp>
#include <hyprland/protocols/xdg-decoration-unstable-v1.hpp>
#include <hyprland/protocols/kde-server-decoration.hpp>
#include <hyprland/src/protocols/WaylandProtocol.hpp>
#include <hyprland/src/helpers/math/Math.hpp>
#include <hyprland/src/helpers/signal/Signal.hpp>
#include <hyprland/src/protocols/types/SurfaceRole.hpp>
// everything these three include is already included above, so the access override reaches only their classes
#define private public
#include <hyprland/src/protocols/XDGShell.hpp>
#include <hyprland/src/protocols/XDGDecoration.hpp>
#include <hyprland/src/protocols/ServerDecorationKDE.hpp>
#undef private

#include "csd.hpp"

bool clientDrawsTitleBar(PHLWINDOW window) {
    if (!window || !PROTO::xdgShell || !PROTO::xdgDecoration || !PROTO::serverDecorationKDE)
        return false;

    for (const auto& tl : PROTO::xdgShell->m_toplevels) {
        if (!tl || !tl->m_resource || tl->m_window.lock() != window)
            continue;

        if (const auto IT = PROTO::xdgDecoration->m_decorations.find(tl->m_resource->resource()); IT != PROTO::xdgDecoration->m_decorations.end())
            return IT->second && IT->second->mostRecentlyRequested == ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE;

        const auto XDG     = tl->m_owner.lock();
        const auto SURFACE = XDG ? XDG->m_surface.lock() : nullptr;
        if (!SURFACE)
            return false;

        for (const auto& deco : PROTO::serverDecorationKDE->m_decos) {
            if (deco && deco->m_surf == SURFACE)
                return deco->m_mostRecentlyRequested == ORG_KDE_KWIN_SERVER_DECORATION_MODE_CLIENT;
        }
        return true;
    }
    return false; // X11, or not a toplevel
}
