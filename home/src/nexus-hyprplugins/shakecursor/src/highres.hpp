#include <future>
#include <hyprland/src/pointer/cursor/CursorManager.hpp>
#include <hyprland/src/render/Texture.hpp>
#include <hyprland/src/helpers/memory/Memory.hpp>
#include <hyprcursor/hyprcursor.hpp>

#include <hyprutils/math/Vector2D.hpp>
#include <string>

class CHighresHandler {
  public:
    CHighresHandler();

    /* refreshes the hyprcursor theme, should be called if config values change */
    void update();

    /* update the currently loaded shape */
    void loadShape(const std::string& name);

    /* xcursor themes: load the large image of the current shape if that was not done yet, true if there is a new one */
    bool prepare();

    SP<Render::ITexture>               getTexture();
    SP<Pointer::Cursor::CCursorBuffer> getBuffer();

  private:
    /* whether hyprland itself uses an xcursor theme */
    bool usesXCursor();
    bool tried = false; // prepare() has run for this shape

    bool enabled = true;

    Hyprcursor::SCursorStyleInfo style;

    UP<std::future<UP<Hyprcursor::CHyprcursorManager>>> managerFuture;
    UP<Hyprcursor::CHyprcursorManager>                  manager;

    /* keep track of loaded theme so we don't reload unnecessarily */
    unsigned int loadedSize = -1;
    std::string  loadedName = "";

    /* current texture and hotspot */
    std::string                        shape = "";
    SP<Render::ITexture>               texture;
    SP<Pointer::Cursor::CCursorBuffer> buffer;
};
