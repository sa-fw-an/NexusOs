import qs.services
import qs.services.shapes
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.widgets.states
import QtQuick
import QtQuick.Layouts

// Toggle tile: a card (token radius / colour / border) with the icon in a tonal cookie, title + subtitle. On = the tint of the current item (Appearance.colors).
Rectangle {
    id: root
    // (DMS dux-qml-common DFab / SettingsDropdownRow: every control names itself for AT-SPI / Orca)
    Accessible.role: Accessible.Button
    Accessible.name: root.title
    Accessible.description: root.subtitle
    Accessible.checkable: true
    Accessible.checked: root.on
    Accessible.focusable: true
    Accessible.onPressAction: root.clicked()
    property string icon: "wifi"
    property string title: ""
    property string subtitle: ""
    property bool on: false
    property bool busy: false // switching (e.g. Bluetooth powering up): the "busy" shape until it lands
    signal clicked()
    property bool hasMore: false // a chevron at the right (and right-click) opens a picker
    signal moreClicked()
    property bool hasMenu: false // right-click and the Menu key ask for a menu instead of the picker
    signal menuRequested(real x, real y)
    // the chevron appears on hover (right-click works any time), so titles keep their full width at rest
    readonly property bool moreShown: root.hasMore && (mouse.containsMouse || moreMouse.containsMouse)
    // DMS CcTile.qml bodyRadius: pressed = the corners tighten (card 12 -> 8) instead of scaling the
    // whole tile, so the text stays pixel-sharp; hover: the off cookie starts to form
    implicitHeight: Appearance.room(56)
    // DMS FocusNavigation / FocusRing: Tab reaches the tile, Space / Enter toggles it, the menu
    // key (or Shift+Enter) opens its picker; a 2 px primary ring shows keyboard focus only
    activeFocusOnTab: true
    Keys.onPressed: event => {
        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ShiftModifier) && root.hasMore) root.moreClicked();
        else if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.clicked();
        else if (root.hasMenu && (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)))) root.menuRequested(24, root.height);
        else if (event.key === Qt.Key_Menu && root.hasMore) root.moreClicked();
        else return;
        event.accepted = true;
    }
    FocusRing { show: root.activeFocus; z: 20 }
    // a disabled tile (no Bluetooth adapter) looked live but did nothing; dim it like a disabled
    // Settings row (GNOME Quick Settings greys an unavailable toggle) and drop the hand cursor
    opacity: root.enabled ? 1 : 0.45
    radius: mouse.pressed ? Appearance.rounding.verysmall : Appearance.rounding.card
    Behavior on radius { Anim { type: Anim.FastSpatial } }
    color: root.on ? Appearance.colors.colCurrent
        : Appearance.colors.colCard
    border.width: root.on ? 0 : 1
    border.color: Appearance.colors.colCardBorder
    // box, icon and words change together; hover lies on top, so neither is ever brighter on the way than at its end
    Behavior on color { CAnim { baseDuration: Appearance.animation.motion.defaultEffects } }
    HoverLayer { hovered: mouse.containsMouse }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Appearance.spacing.s
        anchors.rightMargin: root.moreShown ? 30 : Appearance.spacing.s // as on the left: "Do not disturb" fits
        spacing: Appearance.spacing.s
        Item { // DMS CcMetrics icon box ~36: 4 px more for the title; a cut title shows as a tooltip
            implicitWidth: 36
            implicitHeight: 36
            MaterialShape {
                anchors.fill: parent
                implicitSize: 36
                shape: root.busy ? Shapes.of("busy") : root.on ? MaterialShape.Shape.Cookie9Sided
                    : mouse.containsMouse ? MaterialShape.Shape.Cookie4Sided : MaterialShape.Shape.Circle
                // Tiles style (filledIcons): a solid accent square on every tile (off = a muted accent)
                color: Appearance.style.filledIcons ? (root.on ? Appearance.colors.colPrimary : ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colCard, 0.55))
                    : root.on ? Appearance.colors.colPrimary : Appearance.m3colors.m3surfaceContainerHighest
            }
            MaterialSymbol {
                anchors.centerIn: parent
                text: root.icon
                fill: 1
                iconSize: 20
                color: root.on ? Appearance.colors.colOnPrimary : !Appearance.style.filledIcons ? Appearance.colors.colOnSurface
                    : Appearance.readableInk(Appearance.colors.colOnPrimary, [ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colCard, 0.55)])
                Behavior on color { CAnim { baseDuration: Appearance.animation.motion.defaultEffects } }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            StyledText {
                id: titleText
                Layout.fillWidth: true
                elide: Text.ElideRight
                // wide style fonts (Terminal / Pixel mono) cut "Night light" to "Night lig…"; shrink a little first
                // and what is still too wide goes on two lines, between the words
                readonly property bool fits: smallTitle.advanceWidth <= width
                TextMetrics { id: smallTitle; text: root.title; font.family: titleText.font.family; font.weight: titleText.font.weight; font.variableAxes: titleText.font.variableAxes; font.pixelSize: titleText.minimumPixelSize }
                fontSizeMode: fits ? Text.HorizontalFit : Text.FixedSize
                wrapMode: fits ? Text.NoWrap : Text.WordWrap
                maximumLineCount: fits ? 1 : 2
                lineHeight: fits ? 1 : 0.9
                minimumPixelSize: Appearance.font.pixelSize.smaller
                text: root.title
                color: root.on ? Appearance.colors.colOnCurrent : Appearance.colors.colOnSurface
                Behavior on color { CAnim { baseDuration: Appearance.animation.motion.defaultEffects } }
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.variableAxes: Appearance.font.variableAxes.title
                Binding on font.weight { when: Appearance.style.boldHeadings; value: Font.Bold }
            }
            StyledText {
                id: subText
                Layout.fillWidth: true
                visible: root.subtitle !== ""
                elide: Text.ElideRight
                text: root.subtitle
                color: root.on ? Appearance.colors.colOnCurrent : Appearance.colors.colOnSurfaceVariant
                Behavior on color { CAnim { baseDuration: Appearance.animation.motion.defaultEffects } }
                font.pixelSize: Appearance.font.pixelSize.smaller
            }
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: ev => { if (ev.button === Qt.RightButton && root.hasMenu) root.menuRequested(ev.x, ev.y); else if (ev.button === Qt.RightButton && root.hasMore) root.moreClicked(); else if (ev.button === Qt.LeftButton) root.clicked(); }
    }
    Rectangle { // chevron: opens the picker
        visible: root.moreShown
        Accessible.role: Accessible.Button
        Accessible.name: Translation.tr("More") + ", " + root.title
        Accessible.onPressAction: root.moreClicked()
        anchors.right: parent.right
        anchors.rightMargin: Appearance.spacing.xs
        anchors.verticalCenter: parent.verticalCenter
        width: 26; height: 40; radius: Appearance.rounding.verysmall // flat, not a pill
        color: moreMouse.containsMouse ? ColorUtils.transparentize(root.on ? Appearance.colors.colOnCurrent : Appearance.colors.colOnSurface, 0.88) : "transparent"
        MaterialSymbol { anchors.centerIn: parent; text: root.LayoutMirroring.enabled ? "chevron_left" : "chevron_right"; iconSize: 18; color: root.on ? Appearance.colors.colOnCurrent : Appearance.colors.colOnSurfaceVariant }
        MouseArea { id: moreMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.moreClicked() }
    }
    PopupToolTip { // DMS CcTile: an elided title keeps its full text: full words when they don't fit
        extraVisibleCondition: mouse.containsMouse && (titleText.truncated || subText.truncated)
        text: root.subtitle !== "" ? `${root.title} · ${root.subtitle}` : root.title
    }
}
