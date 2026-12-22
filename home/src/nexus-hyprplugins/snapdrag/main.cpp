// NexusOS snapdrag: reports window move-drags to Hyprland's event socket (socket2) so the
// Quickshell snap overlay (~/.config/quickshell/snap) can show Windows 11-style snap previews.
// Hyprland has no drag start/end event, and Lua can't watch the pointer while a drag owns it.
//
//   snapdrag>>begin,<addr>,<cursorX>,<cursorY>,<x>,<y>,<w>,<h>,<extL>,<extT>,<extR>,<extB>,<class>
//       (x/y/w/h = content box like hyprctl's at/size; ext* = decorations around it: title bar, border)
//   snapdrag>>move,<cursorX>,<cursorY>          (at most ~every 12 ms, only while a move-drag runs)
//   snapdrag>>end,<addr>,<cursorX>,<cursorY>
//
// Covers title-bar drags (hyprbars) and SUPER+drag alike: both go through the layout drag controller.
// Idle cost: nothing runs unless a drag is in progress.
//
// Lua: hl.plugin.snapdrag.regrab(w, h)  resize the window being dragged to w x h (logical px),
//      keeping the cursor at the same relative spot of the title bar, and continue the drag.
//      hl.plugin.snapdrag.place(addr, x, y, w, h [, content])  put a floating window at the given
//      OUTER box (title bar and border included), animated; content = true: x/y/w/h is the content box.
#define WLR_USE_UNSTABLE

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/layout/target/Target.hpp>
#include <hyprland/src/ipc/s2/S2.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/window/WindowMetadata.hpp>
#include <hyprland/src/render/decorations/DecorationPositioner.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>

#include <chrono>
#include <format>

extern "C" {
#include <lua.h>
#include <lauxlib.h>
}

static HANDLE              PHANDLE = nullptr;
static CHyprSignalListener g_motion, g_ended;
static bool                g_dragging  = false;
static bool                g_regrabbing = false;
static std::string         g_addr;
static Vector2D            g_lastSent = {-1, -1};
static std::chrono::steady_clock::time_point g_lastTime;

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

static void post(std::string data) {
    IPC::Socket2::sock()->postEvent({.event = "snapdrag", .data = std::move(data)});
}

static PHLWINDOW dragWindow() {
    const auto& DC = g_layoutManager->dragController();
    if (DC->mode() != MBIND_MOVE)
        return nullptr;
    const auto T = DC->target();
    if (!T)
        return nullptr;
    return T->window();
}

static void onMotion() {
    if (g_regrabbing)
        return;
    const auto W = dragWindow();
    if (!W)
        return;
    const auto C   = g_pInputManager->getMouseCoordsInternal();
    const auto NOW = std::chrono::steady_clock::now();
    if (!g_dragging) {
        // a maximized window is put back to its floating geometry on the first moves: report the
        // drag once that happened, with the geometry it is dragged at
        if (Fullscreen::controller()->isFullscreen(W))
            return;
        g_dragging = true;
        g_addr     = std::format("0x{:x}", (uintptr_t)W.get());
        const auto B = W->layoutTarget()->position();
        const auto E = g_pDecorationPositioner->getWindowDecorationReserved(W);
        post(std::format("begin,{},{},{},{},{},{},{},{},{},{},{},{}", g_addr, (int)C.x, (int)C.y, (int)B.x, (int)B.y, (int)B.w, (int)B.h, (int)E.topLeft.x, (int)E.topLeft.y,
                         (int)E.bottomRight.x, (int)E.bottomRight.y, W->metadata().appID()));
        g_lastSent = C;
        g_lastTime = NOW;
        return;
    }
    if (C == g_lastSent || NOW - g_lastTime < std::chrono::milliseconds(12))
        return;
    g_lastSent = C;
    g_lastTime = NOW;
    post(std::format("move,{},{}", (int)C.x, (int)C.y));
}

static void onEnded() {
    if (g_regrabbing || !g_dragging)
        return;
    g_dragging = false;
    const auto C = g_pInputManager->getMouseCoordsInternal();
    post(std::format("end,{},{},{}", g_addr, (int)C.x, (int)C.y));
}

static int luaRegrab(lua_State* L) {
    const double W = luaL_checknumber(L, 1), H = luaL_checknumber(L, 2);
    const auto&  DC = g_layoutManager->dragController();
    const auto   T  = DC->target();
    if (DC->mode() != MBIND_MOVE || !T || !T->window() || W < 50 || H < 50)
        return 0;
    const auto C   = g_pInputManager->getMouseCoordsInternal();
    const auto B   = T->position();
    const double FX = B.w > 0 ? std::clamp((C.x - B.x) / B.w, 0.0, 1.0) : 0.5;
    // keep the grab height (it is on the title bar), keep the relative x like Windows does
    CBox nb = {C.x - FX * W, B.y, W, H};
    g_regrabbing = true;
    g_layoutManager->endDragTarget();
    g_layoutManager->setTargetGeom(nb, T);
    g_layoutManager->beginDragTarget(T, MBIND_MOVE);
    g_regrabbing = false;
    return 0;
}

static PHLWINDOW windowByAddr(const std::string& addr) {
    for (auto& w : Desktop::windowState()->windows()) {
        if (w && std::format("0x{:x}", (uintptr_t)w.get()) == addr)
            return w;
    }
    return nullptr;
}

static int luaPlace(lua_State* L) {
    const std::string ADDR = luaL_checkstring(L, 1);
    double            x = luaL_checknumber(L, 2), y = luaL_checknumber(L, 3), w = luaL_checknumber(L, 4), h = luaL_checknumber(L, 5);
    const bool        CONTENT = lua_toboolean(L, 6);
    const auto        W       = windowByAddr(ADDR);
    if (!validMapped(W) || !W->layoutTarget() || !W->isFloating())
        return 0;
    if (!CONTENT) {
        const auto E = g_pDecorationPositioner->getWindowDecorationReserved(W);
        x += E.topLeft.x;
        y += E.topLeft.y;
        w -= E.topLeft.x + E.bottomRight.x;
        h -= E.topLeft.y + E.bottomRight.y;
    }
    if (w < 50 || h < 50)
        return 0;
    g_layoutManager->setTargetGeom(CBox{x, y, w, h}.round(), W->layoutTarget());
    return 0;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    PHANDLE = handle;

    if (std::string(__hyprland_api_get_hash()) != std::string(__hyprland_api_get_client_hash()))
        throw std::runtime_error("[snapdrag] version mismatch");

    g_motion = g_layoutManager->dragController()->m_events.motion.listen([] { onMotion(); });
    g_ended  = g_layoutManager->dragController()->m_events.ended.listen([] { onEnded(); });

    HyprlandAPI::addLuaFunction(PHANDLE, "snapdrag", "regrab", ::luaRegrab);
    HyprlandAPI::addLuaFunction(PHANDLE, "snapdrag", "place", ::luaPlace);

    return {"snapdrag", "Reports window drags on socket2 for the NexusOS snap overlay", "NexusOS", "1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    g_motion.reset();
    g_ended.reset();
}
