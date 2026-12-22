// NexusOS xdgminimize: makes the client-side minimize button (GTK/libadwaita, Chromium CSD) work under Hyprland.
// Hyprland 0.57 advertises only the fullscreen + maximize wm_capabilities to xdg toplevels (GTK greys its minimize
// button) and drops xdg_toplevel.set_minimized (CWindow::onUpdateState ignores request.minimized).
// This plugin
//   1. re-advertises wm_capabilities = fullscreen, maximize, MINIMIZE on every xdg toplevel (then a configure,
//      as the xdg-shell spec requires when capabilities change), and
//   2. forwards each set_minimized request to Hyprland's own `window.minimize` event (the one foreign-toplevel
//      taskbars use), so Lua decides what minimize means: custom/minimize.lua moves the window to
//      special:minimized exactly like SUPER+H.
// Robustness (fixed 2026-12-10 after a fresh login showed caps=51): capabilities are sent when the window is created
// AND again when it maps (a capabilities event racing the client's initial configure was lost about half the time),
// and listeners are keyed by object, not address (a closed toplevel's address is often reused by the next one).
// Lua: hl.plugin.xdgminimize.status() (nexus-smoke row "xdgminimize"), hl.plugin.xdgminimize.scan().
// Idle cost: none (one signal listener per toplevel, fired only on state requests).
// References: khalid151/hyprland-minimize-plugin (special:minimized as the minimize target, hyprpm layout),
// Hyprland src/protocols/ForeignToplevelWlr.cpp (window.minimize emission), src/protocols/XDGShell.cpp.
#define WLR_USE_UNSTABLE
#include <unordered_map>
#include <format>
extern "C" {
#include <lua.h>
#include <lauxlib.h>
}
#include <algorithm>
#include <any>
#include <vector>
#include <optional>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/protocols/xdg-shell.hpp>
#include <hyprland/src/protocols/WaylandProtocol.hpp>
#include <hyprland/src/helpers/math/Math.hpp>
#include <hyprland/src/helpers/signal/Signal.hpp>
#include <hyprland/src/protocols/types/SurfaceRole.hpp>
// only the xdg-shell classes need their private members (toplevel resource, the protocol's toplevel list);
// everything they include is already included above, so the access override touches nothing else
#define private public
#include <hyprland/src/protocols/XDGShell.hpp>
#undef private

static HANDLE                                                  PHANDLE = nullptr;
static CHyprSignalListener                                     g_create, g_open;
static int g_nCreate = 0, g_nScan = 0, g_nAdvertised = 0, g_nForwarded = 0;
struct SAttached {
    WP<CXDGToplevelResource> tl; // a freed toplevel's address is often reused by the next one: compare the object
    CHyprSignalListener      listener;
};
static std::unordered_map<CXDGToplevelResource*, SAttached> g_listeners;

static void advertise(const SP<CXDGToplevelResource>& tl) {
    if (!tl || !tl->m_resource || tl->m_resource->version() < 5)
        return;
    wl_array arr;
    wl_array_init(&arr);
    for (auto cap : {XDG_TOPLEVEL_WM_CAPABILITIES_FULLSCREEN, XDG_TOPLEVEL_WM_CAPABILITIES_MAXIMIZE, XDG_TOPLEVEL_WM_CAPABILITIES_MINIMIZE}) {
        auto p = sc<uint32_t*>(wl_array_add(&arr, sizeof(uint32_t)));
        *p     = cap;
    }
    tl->m_resource->sendWmCapabilities(&arr);
    g_nAdvertised++;
    wl_array_release(&arr);
    if (auto owner = tl->m_owner.lock())
        owner->scheduleConfigure();
}

static void attach(const SP<CXDGToplevelResource>& tl) {
    if (!tl)
        return;
    if (auto it = g_listeners.find(tl.get()); it != g_listeners.end() && it->second.tl.lock() == tl)
        return;
    advertise(tl);
    WP<CXDGToplevelResource> weak = tl;
    g_listeners[tl.get()]         = {weak, nullptr};
    g_listeners[tl.get()].listener = tl->m_events.stateChanged.listen([weak] {
        const auto T = weak.lock();
        if (!T || !T->m_state.requestsMinimize.value_or(false))
            return;
        if (const auto W = T->m_window.lock())
            { g_nForwarded++; Event::bus()->m_events.window.minimize.emit(W, true); }
    });
}

static void scan() {
    g_nScan++;
    if (!PROTO::xdgShell)
        return;
    // prune listeners of toplevels that are gone (never from inside a signal callback), so a reused address re-attaches
    std::erase_if(g_listeners, [](const auto& kv) {
        return kv.second.tl.expired();
    });
    for (auto& tl : PROTO::xdgShell->m_toplevels)
        attach(tl);
}

// Lua: hl.plugin.xdgminimize.status() -> "create=N scan=N toplevels=N attached=N advertised=N forwarded=N proto=0|1"
//      hl.plugin.xdgminimize.scan()   -> attach to every current xdg toplevel now
static int luaStatus(lua_State* L) {
    const auto s = std::format("create={} scan={} toplevels={} attached={} advertised={} forwarded={} proto={}", g_nCreate, g_nScan,
                               PROTO::xdgShell ? PROTO::xdgShell->m_toplevels.size() : 0, g_listeners.size(), g_nAdvertised, g_nForwarded, PROTO::xdgShell ? 1 : 0);
    lua_pushstring(L, s.c_str());
    return 1;
}
static int luaScan(lua_State* L) {
    scan();
    return 0;
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    PHANDLE = handle;
    if (std::string(__hyprland_api_get_hash()) != std::string(__hyprland_api_get_client_hash()))
        throw std::runtime_error("[xdgminimize] version mismatch: rebuild against the running Hyprland");
    // every new window: attach to its xdg toplevel (and any toplevel created since the last scan)
    g_create = Event::bus()->m_events.window.create.listen([](PHLWINDOW) { g_nCreate++; scan(); });
    // ...and again when the window maps: a capabilities event that raced the client's initial configure was lost
    // (seen as caps=51 in about half of the launches), after the map the client always applies it
    g_open = Event::bus()->m_events.window.open.listen([](PHLWINDOW w) {
        if (!PROTO::xdgShell || !w)
            return;
        for (auto& tl : PROTO::xdgShell->m_toplevels) {
            if (tl && tl->m_window.lock() == w) {
                attach(tl);
                advertise(tl);
            }
        }
    });
    scan(); // windows that already exist
    HyprlandAPI::addLuaFunction(PHANDLE, "xdgminimize", "status", ::luaStatus);
    HyprlandAPI::addLuaFunction(PHANDLE, "xdgminimize", "scan", ::luaScan);
    return {"xdgminimize", "Client-side minimize for xdg toplevels (capability + set_minimized -> window.minimize)", "NexusOS", "1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    g_create.reset();
    g_open.reset();
    g_listeners.clear();
}
