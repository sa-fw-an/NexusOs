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
//      hl.plugin.snapdrag.snapped("0x..,0x..")  the windows that are snapped now. Resizing one of them moves
//      the shared edge: the snapped windows on the other side of it follow, as on Windows and macOS.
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

#include <hyprland/src/event/EventBus.hpp>

#include <algorithm>
#include <chrono>
#include <format>
#include <set>
#include <vector>

extern "C" {
#include <lua.h>
#include <lauxlib.h>
}

static HANDLE              PHANDLE = nullptr;
static CHyprSignalListener g_motion, g_ended, g_button;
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

// ---- resizing snapped windows together ----
struct SBefore {
    PHLWINDOWREF window;
    CBox         content, outer; // when the button went down
};
struct SShared {
    size_t at;    // in g_before
    bool   start; // its left / top edge is the shared one, otherwise the right / bottom edge
};
struct SAxis {
    bool                 looked = false;
    bool                 start  = false; // the resized window is held at its left / top edge
    std::vector<SShared> windows; // the resized one is not in it
    double               least = 0, most = 0; // how far the edge may go
};
static std::set<std::string> g_snapped;
static std::vector<SBefore>  g_before;
static SAxis                 g_axes[2]; // x, y
static bool                  g_resizing = false;
static Vector2D              g_pressed;

static std::string addressOf(const PHLWINDOW& w) {
    return std::format("0x{:x}", (uintptr_t)w.get());
}

static double from(const CBox& b, int axis) {
    return axis ? b.y : b.x;
}
static double length(const CBox& b, int axis) {
    return axis ? b.h : b.w;
}
static double edge(const CBox& b, int axis, bool start) {
    return from(b, axis) + (start ? 0 : length(b, axis));
}

static bool resizeMode() {
    const auto M = g_layoutManager->dragController()->mode();
    return M == MBIND_RESIZE || M == MBIND_RESIZE_FORCE_RATIO || M == MBIND_RESIZE_BLOCK_RATIO;
}

// A drag tells of itself only after the first step, so the boxes are taken at every press
static void onButton(const IPointer::SButtonEvent& e) {
    if (e.state != WL_POINTER_BUTTON_STATE_PRESSED || g_resizing)
        return;
    g_before.clear();
    g_pressed = g_pInputManager->getMouseCoordsInternal();
    if (g_snapped.size() < 2)
        return;
    for (const auto& w : Desktop::windowState()->windows()) {
        if (!validMapped(w) || !w->isFloating() || !w->layoutTarget() || !g_snapped.contains(addressOf(w)) || Fullscreen::controller()->isFullscreen(w))
            continue;
        const auto B = w->layoutTarget()->position();
        const auto E = g_pDecorationPositioner->getWindowDecorationReserved(w);
        g_before.push_back({w, B, CBox{B.x - E.topLeft.x, B.y - E.topLeft.y, B.w + E.topLeft.x + E.bottomRight.x, B.h + E.topLeft.y + E.bottomRight.y}});
    }
}

// How much smaller the window may get along this axis
static double spare(const SBefore& b, int axis) {
    const auto W   = b.window.lock();
    const auto MIN = W->layoutTarget()->minSize().value_or(Vector2D{0, 0});
    return std::max(0.0, length(b.content, axis) - std::max(axis ? 120.0 : 200.0, axis ? MIN.y : MIN.x));
}

// How much larger
static double room(const SBefore& b, int axis) {
    const auto MAX = b.window->layoutTarget()->maxSize();
    return MAX ? std::max(0.0, (axis ? MAX->y : MAX->x) - length(b.content, axis)) : 1e6;
}

// Everything on both sides of the edge that `self` is resized at, as far as the windows touch each other along it
static void findShared(SAxis& a, size_t self, int axis, bool start) {
    constexpr double  REACH = 40; // gaps between zones are at most 2 * gaps_in
    std::vector<char> side(g_before.size(), 0); // 1 = same side as self, 2 = the other
    side[self]      = 1;
    const auto SELF = g_before[self].window.lock();
    for (bool more = true; more;) {
        more = false;
        for (size_t i = 0; i < g_before.size(); i++) {
            const auto W = g_before[i].window.lock();
            if (side[i] || !validMapped(W) || W->m_workspace != SELF->m_workspace)
                continue;
            for (size_t k = 0; k < g_before.size() && !side[i]; k++) {
                if (!side[k])
                    continue;
                const bool   OTHERSTART = side[k] == 1 ? !start : start; // the edge that would lie against k
                const auto & A = g_before[k].outer, &B = g_before[i].outer;
                const double GAP    = std::abs(edge(B, axis, OTHERSTART) - edge(A, axis, !OTHERSTART));
                const double SHARED = std::min(edge(A, !axis, false), edge(B, !axis, false)) - std::max(from(A, !axis), from(B, !axis));
                if (GAP <= REACH && SHARED > REACH) {
                    side[i] = side[k] == 1 ? 2 : 1;
                    more    = true;
                }
            }
        }
    }
    a.least = -1e6;
    a.most  = 1e6;
    for (size_t i = 0; i < g_before.size(); i++) {
        if (!side[i])
            continue;
        const bool START = side[i] == 1 ? start : !start;
        const double LESS = spare(g_before[i], axis), MORE = room(g_before[i], axis);
        a.most  = std::min(a.most, START ? LESS : MORE);
        a.least = std::max(a.least, -(START ? MORE : LESS));
        if (i != self)
            a.windows.push_back({i, START});
    }
}

static CBox moved(CBox b, int axis, bool start, double by) {
    double &at = axis ? b.y : b.x, &size = axis ? b.h : b.w;
    if (start)
        at += by;
    size += start ? -by : by;
    return b;
}

static void onResize() {
    const auto T = g_layoutManager->dragController()->target();
    const auto W = T ? T->window() : nullptr;
    if (!W || !T->floating())
        return;
    const auto SELF = std::ranges::find_if(g_before, [&](const auto& b) { return b.window.lock() == W; });
    if (SELF == g_before.end())
        return;

    g_resizing = true;
    const auto C   = g_pInputManager->getMouseCoordsInternal();
    CBox       now = T->position();
    std::vector<CBox> boxes;
    for (const auto& b : g_before)
        boxes.push_back(b.content);
    std::vector<char> changed(g_before.size(), 0);
    bool              held = false;

    for (int axis = 0; axis < 2; axis++) {
        const double AT = edge(now, axis, true) - edge(SELF->content, axis, true), END = edge(now, axis, false) - edge(SELF->content, axis, false);
        auto&        a  = g_axes[axis];
        if (!a.looked && std::abs(AT) < 1 && std::abs(END) < 1)
            continue;
        if (!a.looked) {
            a.looked = true;
            a.start  = std::abs(AT) > std::abs(END);
            findShared(a, SELF - g_before.begin(), axis, a.start);
        }
        if (a.windows.empty())
            continue;
        // From the pointer: Hyprland's own snapping (general:snap) holds the edge to the neighbour that moves with it.
        // It stops where a window on either side is as small as it gets.
        const double IS = a.start ? AT : END, BY = std::clamp(axis ? C.y - g_pressed.y : C.x - g_pressed.x, a.least, a.most);
        if (BY != IS) {
            now  = moved(now, axis, a.start, BY - IS);
            held = true;
        }
        for (const auto& s : a.windows) {
            boxes[s.at]   = moved(boxes[s.at], axis, s.start, BY);
            changed[s.at] = 1;
        }
    }
    if (held) {
        T->setPositionGlobal(now.round());
        T->warpPositionSize();
    }
    for (size_t i = 0; i < boxes.size(); i++) {
        const auto O = g_before[i].window.lock();
        if (!changed[i] || !validMapped(O) || !O->layoutTarget())
            continue;
        O->layoutTarget()->damageEntire();
        g_layoutManager->setTargetGeom(boxes[i].round(), O->layoutTarget());
        O->layoutTarget()->warpPositionSize();
        O->layoutTarget()->damageEntire();
    }
}

static void onMotion() {
    if (g_regrabbing)
        return;
    if (resizeMode()) {
        onResize();
        return;
    }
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
    g_resizing = false;
    g_axes[0] = g_axes[1] = {};
    g_before.clear();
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

static int luaSnapped(lua_State* L) {
    g_snapped.clear();
    std::string list = luaL_checkstring(L, 1);
    for (size_t at = 0; at < list.size();) {
        const size_t END = std::min(list.find(',', at), list.size());
        g_snapped.insert(list.substr(at, END - at));
        at = END + 1;
    }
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

    g_button = Event::bus()->m_events.input.mouse.button.listen([](IPointer::SButtonEvent e, Event::SCallbackInfo&) { onButton(e); });

    HyprlandAPI::addLuaFunction(PHANDLE, "snapdrag", "regrab", ::luaRegrab);
    HyprlandAPI::addLuaFunction(PHANDLE, "snapdrag", "snapped", ::luaSnapped);
    HyprlandAPI::addLuaFunction(PHANDLE, "snapdrag", "place", ::luaPlace);

    return {"snapdrag", "Reports window drags on socket2 for the NexusOS snap overlay", "NexusOS", "1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    g_motion.reset();
    g_ended.reset();
    g_button.reset();
    g_before.clear();
}
