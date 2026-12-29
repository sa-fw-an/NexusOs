#include <any>    // IWYU pragma: keep
#include <chrono> // IWYU pragma: keep
#define private public
#include <hyprland/src/pointer/cursor/CursorManager.hpp>
#undef private

#include <hyprland/src/debug/log/Logger.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/config/ConfigValue.hpp>
#include <hyprcursor/hyprcursor.hpp>
#include <hyprutils/memory/UniquePtr.hpp>

#include <chrono>
#include <cmath>
#include <future>

#include "highres.hpp"
#include "other/XCursorImage.hpp"
#include "config/ConfigManager.hpp"

CHighresHandler::CHighresHandler() {
    // load on creation
    update();

    // and reload on config reload
    static const auto LISTENER = Event::bus()->m_events.config.reloaded.listen([&]() -> void { update(); });
}

static void hcLogger(enum eHyprcursorLogLevel level, char* message) {
    if (level == HC_LOG_TRACE)
        return;
    LOG(Log::INFO, "[hc (dynamic)] {}", message);
}

void CHighresHandler::update() {
    static auto PUSEHYPRCURSOR = CConfigValue<Config::INTEGER>("cursor:enable_hyprcursor");

    if (!g_pConfigHandler->isEnabled() || !CONFIG(highresEnabled) || !*PUSEHYPRCURSOR || !CONFIG(shakeEnabled) || usesXCursor()) {
        // free manager if no longer enabled
        manager = nullptr;
        texture = nullptr;
        buffer  = nullptr;
        tried   = false;

        return;
    }

    std::string  name = Pointer::Cursor::mgr()->m_theme;
    unsigned int size = CONFIG(highresSize) != -1 ?
        CONFIG(highresSize) :
        std::round(Pointer::Cursor::mgr()->m_currentStyleInfo.size * CONFIG(shakeBase) * 1.5f); // * 1.5f to accommodate for slight growth

    // we already have loaded the same theme and size
    if (manager && loadedName == name && loadedSize == size)
        return;

    // we are currently loading another theme
    if (managerFuture) {
        // in this case we don't do anything as proceeding would block until the future is done
        // we just skip the update, but when retrieving the future we check again and then these changes will be loaded

        LOG(Log::INFO, "Skipping hyprcursor theme reload for dynamic cursors because one is already being loaded");
        return;
    }

    style = Hyprcursor::SCursorStyleInfo{size};

    loadedSize = size;
    loadedName = name;

    LOG(Log::INFO, "Reading hyprcursor theme for dynamic cursors");

    auto options                 = Hyprcursor::SManagerOptions();
    options.logFn                = hcLogger;
    options.allowDefaultFallback = true;

    // we need to create the manager on the main thread because it's not thread safe
    // see the `currentMeta` pointer in `meta.cpp` in the hyprcursor source code
    auto tempManager = makeUnique<Hyprcursor::CHyprcursorManager>(name.empty() ? nullptr : name.c_str(), options);

    if (!tempManager->valid()) {
        LOG(Log::ERR, "Hyprcursor for dynamic cursors failed reading theme '{}', using the small images", name);
        manager = nullptr;
        return;
    }

    LOG(Log::INFO, "Creating future for loading hyprcursor theme for dynamic cursors");

    auto fut = std::async(std::launch::async, [name, size, style = style, tempManager = std::move(tempManager)]() mutable -> UP<Hyprcursor::CHyprcursorManager> {
        LOG(Log::INFO, "Starting to render hyprcursor theme '{}' of size {} for dynamic cursors asynchronously ...", name, size);
        auto time = std::chrono::system_clock::now();

        if (!tempManager->loadThemeStyle(style)) {
            LOG(Log::ERR, "... failed to render hyprcursor for dynamic cursors, using the small images");
            return nullptr;
        }

        float ms = std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::system_clock::now() - time).count();
        LOG(Log::INFO, "... hyprcursor for dynamic cursors finished rendering, took {}ms", ms);

        return std::move(tempManager);
    });

    manager       = nullptr; // free old manager
    managerFuture = makeUnique<std::future<UP<Hyprcursor::CHyprcursorManager>>>(std::move(fut));
}

bool CHighresHandler::usesXCursor() {
    static auto PUSEHYPRCURSOR = CConfigValue<Config::INTEGER>("cursor:enable_hyprcursor");

    return !*PUSEHYPRCURSOR || !Pointer::Cursor::mgr()->m_hyprcursor || !Pointer::Cursor::mgr()->m_hyprcursor->valid();
}

/*
XCursor themes: reads the one image that is needed, in the size of the full magnification.
*/
bool CHighresHandler::prepare() {
    if (tried || !CONFIG(highresEnabled) || !usesXCursor())
        return false;

    tried = true;

    std::string name = shape == "clientside" ? CONFIG(highresFallback) : shape;
    if (name.empty() && Pointer::Cursor::mgr()->m_ourBufferConnected)
        name = Pointer::Cursor::mgr()->m_lastCursorName; // no shape was set since the plugin was loaded
    if (name.empty() || name == "clientside")
        return false; // the image belongs to the app, there is no larger one

    auto&       xcursor = Pointer::Cursor::mgr()->m_xcursor;
    const float ZOOM    = CONFIG(shakeLimit) > 1 ? CONFIG(shakeLimit) : CONFIG(shakeBase) * 1.5f;
    const int   SIZE    = CONFIG(highresSize) != -1 ? CONFIG(highresSize) : std::round(Pointer::Cursor::mgr()->getScaledSize() * ZOOM);

    auto        image = loadXCursorPicture(xcursor->m_themeName, name, SIZE);
    if (!image) {
        const auto LEGACY = xcursor->getLegacyShapeName(name);
        if (!LEGACY.empty())
            image = loadXCursorPicture(xcursor->m_themeName, LEGACY, SIZE);
    }

    if (!image)
        return false;

    buffer = makeShared<Pointer::Cursor::CCursorBuffer>(reinterpret_cast<const uint8_t*>(image->pixels.data()), Vector2D{image->width, image->height},
                                                        Vector2D{image->hotspotX, image->hotspotY});

    texture = g_pHyprRenderer->createTexture(SP<Aquamarine::IBuffer>(buffer));
    return true;
}

void CHighresHandler::loadShape(const std::string& name) {
    if (usesXCursor()) {
        // prepare() reads it when it is needed
        if (shape != name) {
            shape   = name;
            texture = nullptr;
            buffer  = nullptr;
            tried   = false;
        }
        return;
    }

    shape = name;

    if (!manager) {
        // don't show old, potentially outdated shapes
        texture = nullptr;
        buffer  = nullptr;

        if (!managerFuture || managerFuture->wait_for(std::chrono::seconds(0)) != std::future_status::ready)
            return;

        LOG(Log::INFO, "Future for hyprcursor theme for dynamic cursors is ready, using new theme");
        manager       = managerFuture->get();
        managerFuture = nullptr;

        if (!manager)
            return; // could've failed
        else {
            // in case someone has updated the theme again in the meantime
            update();
            if (!manager)
                return; // new manager could be on the way
        }
    }

    Hyprcursor::SCursorShapeData data = manager->getShape(name.c_str(), style);

    // try load fallback image
    if (data.images.size() == 0) {
        data = manager->getShape(CONFIG(highresFallback).c_str(), style);

        if (data.images.size() == 0) {
            LOG(Log::WARN, "Failed to load fallback shape {}, for shape {}!", CONFIG(highresFallback), name);

            texture = nullptr;
            buffer  = nullptr;
            return;
        }
    }

    buffer = makeShared<Pointer::Cursor::CCursorBuffer>(data.images[0].surface, Vector2D{data.images[0].size, data.images[0].size},
                                                        Vector2D{data.images[0].hotspotX, data.images[0].hotspotY});

    texture = g_pHyprRenderer->createTexture(SP<Aquamarine::IBuffer>(buffer));
}

SP<Render::ITexture> CHighresHandler::getTexture() {
    return texture;
}

SP<Pointer::Cursor::CCursorBuffer> CHighresHandler::getBuffer() {
    return buffer;
}
