#pragma once

#define WLR_USE_UNSTABLE

#include <hyprland/src/render/decorations/IHyprWindowDecoration.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/gl/GLTexture.hpp>
#include <hyprland/src/devices/IPointer.hpp>
#include <hyprland/src/devices/ITouch.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRule.hpp>
#include <hyprland/src/helpers/AnimatedVariable.hpp>
#include <hyprland/src/helpers/time/Time.hpp>
#include <hyprland/src/helpers/signal/Signal.hpp>
#include "globals.hpp"

#define private public
#include <hyprland/src/managers/input/InputManager.hpp>
#undef private

namespace Event {
    struct SCallbackInfo;
}

class CHyprBar : public IHyprWindowDecoration {
  public:
    CHyprBar(PHLWINDOW);
    virtual ~CHyprBar();

    virtual SDecorationPositioningInfo getPositioningInfo();

    virtual void                       onPositioningReply(const SDecorationPositioningReply& reply);

    virtual void                       draw(Render::CRenderContext& ctx, PHLMONITOR monitor, const float& a, const Render::SWindowRenderPresentation& presentation);

    virtual eDecorationType            getDecorationType();

    virtual void                       updateWindow(PHLWINDOW);

    virtual void                       damageEntire();

    virtual eDecorationLayer           getDecorationLayer();

    virtual uint64_t                   getDecorationFlags();

    bool                               m_bButtonsDirty = true;

    virtual std::string                getDisplayName();

    PHLWINDOW                          getOwner();

    void                               updateRules();
    void                               setTitle(std::optional<std::string> title);
    void                               onConfigReloaded();
    void                               endTip();

    WP<CHyprBar>                       m_self;

  private:
    SBoxExtents                m_seExtents;

    PHLWINDOWREF               m_pWindow;

    CBox                       m_bAssignedBox;

    SP<Render::ITexture>       m_pTextTex;

    bool                       m_bWindowSizeChanged = false;
    bool                       m_hidden             = false;
    bool                       m_bTitleColorChanged = false;
    std::optional<CHyprColor>  m_lastTitleColor; // NexusOS: the colour m_pTextTex was drawn with
    bool                       m_bButtonHovered     = false;
    bool                       m_bBarHovered        = false;
    bool                       m_bLastEnabledState  = false;
    bool                       m_bWindowHasFocus    = false;
    std::optional<CHyprColor>  m_bForcedBarColor;
    std::optional<CHyprColor>  m_bForcedTitleColor;
    std::optional<std::string> m_forcedTitle;

    Time::steady_tp            m_lastMouseDown = Time::steadyNow();

    PHLANIMVAR<CHyprColor>     m_cRealBarColor;

    Vector2D                   cursorRelativeToBar();

    void                       renderPass(Render::CRenderContext& ctx, PHLMONITOR, float const& a);
    CHyprColor                 titleColor();
    void                       renderBarTitle(const Vector2D& bufferSize, const float scale);
    void renderBarButtons(Render::CRenderContext& ctx, CBox* barBox, const float scale, const float a);
    void renderBarButtonsText(Render::CRenderContext& ctx, CBox* barBox, const float scale, const float a);
    void damageOnButtonHover();
    void updateTip();

    bool inputIsValid(const std::optional<ITouch::SDownEvent>& touchEvent = std::nullopt);
    void onMouseButton(Event::SCallbackInfo& info, IPointer::SButtonEvent e);
    void onTouchDown(Event::SCallbackInfo& info, ITouch::SDownEvent e);
    void onTouchUp(Event::SCallbackInfo& info, ITouch::SUpEvent e);
    void onMouseMove(Vector2D coords);
    void onTouchMove(Event::SCallbackInfo& info, ITouch::SMotionEvent e);

    void handleDownEvent(Event::SCallbackInfo& info, std::optional<ITouch::SDownEvent> touchEvent);
    void handleUpEvent(Event::SCallbackInfo& info);
    void watchTouchEnd(const ITouch::SDownEvent& e);
    bool startTopEdgeResize(Event::SCallbackInfo& info, PHLWINDOW window, const Vector2D& coords);
    void handleMovement();
    void endTouchDrag();
    bool doButtonPress(Config::INTEGER barPadding, Config::INTEGER barButtonPadding, Config::INTEGER barHeight, Vector2D COORDS, bool BUTTONSRIGHT);

    CBox assignedBoxGlobal();

    CHyprSignalListener m_pMouseButtonCallback;
    CHyprSignalListener m_pTouchDownCallback;
    CHyprSignalListener m_pTouchUpCallback;
    CHyprSignalListener m_pTouchCancelCallback;
    CHyprSignalListener m_pTouchDestroyCallback;

    CHyprSignalListener m_pTouchMoveCallback;
    CHyprSignalListener m_pMouseMoveCallback;

    std::string         m_szLastTitle;
    int                 m_iLastScaledTextSize = 0;

    bool                m_bDraggingThis  = false;
    bool                m_bTouchEv       = false;
    bool                m_bDragPending   = false;
    bool                m_bCancelledDown = false;
    bool                m_bTouchFloated  = false; // what a finger drag changed, for its end
    bool                m_bTouchPinned   = false;
    int                 m_touchId        = 0;
    uint32_t            m_heldButton     = 0; // the mouse button of the press this bar took
    std::vector<uint32_t> m_otherButtons;    // pressed during that press, their releases are swallowed too

    // store hover state for buttons as a bitfield
    unsigned int m_iButtonHoverState = 0;

    // the button the shell shows a label for, -1: none
    struct STip {
        int  button = -1, x = 0, y = 0;
        bool maximized                         = false;
        bool operator==(const STip& other) const = default;
    } m_tip;
    CBox m_tipBox;        // where the bar was then
    uintptr_t m_tipWindow = 0;
    int  m_tipMuted = -1; // pressed: no label until the pointer has left it

    // for dynamic updates
    int    m_iLastHeight = 0;

    size_t getVisibleButtonCount(Config::INTEGER barButtonPadding, Config::INTEGER barPadding, const Vector2D& bufferSize, const float scale);

    friend class CBarPassElement;
};
