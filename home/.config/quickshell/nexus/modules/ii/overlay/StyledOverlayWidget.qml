pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common.effects
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets.place

/*
 * To make an overlay widget:
 * 1. Create a modules/overlay/<yourWidget>/<YourWidget>.qml, using this as the base class and declare your widget content as contentItem
 * 2. Add an entry to OverlayContext.availableWidgets with identifier=<yourWidgetIdentifier>
 * 3. Add an entry in Persistent.states.overlay.<yourWidgetIdentifier> with x, y, width, height, pinned, clickthrough properties set to reasonable defaults
 * 4. Add an entry in OverlayWidgetDelegateChooser with roleValue=<yourWidgetIdentifier> and Declare your widget in there
 * Use existing entries as reference.
 */
AbstractOverlayWidget {
    id: root

    // To be defined by subclasses
    required property Item contentItem
    property bool fancyBorders: true
    property bool showCenterButton: false
    property bool showClickabilityButton: true

    // Defaults
    required property var modelData
    readonly property string identifier: modelData.identifier
    readonly property string materialSymbol: modelData.materialSymbol ?? "widgets"
    property string title: modelData.name ?? identifier.replace(/([A-Z])/g, " $1").replace(/^./, function(str){ return str.toUpperCase(); })
    property var persistentStateEntry: Persistent.states.overlay[identifier]
    property real radius: Appearance.rounding.windowRounding
    property real minimumWidth: contentItem.implicitWidth
    property real minimumHeight: contentItem.implicitHeight
    property real resizeMargin: 8
    property real padding: Appearance.spacing.s
    property real contentRadius: radius - padding

    // Resizing
    function getXResizeDirection(x) {
        return (x < root.resizeMargin) ? -1 : (x > root.width - root.resizeMargin) ? 1 : 0
    }
    function getYResizeDirection(y) {
        return (y < root.resizeMargin) ? -1 : (y > root.height - root.resizeMargin) ? 1 : 0
    }
    hoverEnabled: true
    property bool resizable: true
    property bool resizing: false
    property int resizeXDirection: getXResizeDirection(mouseX)
    property int resizeYDirection: getYResizeDirection(mouseY)
    draggable: GlobalStates.overlayOpen
    drag.target: undefined
    animateXPos: !dragHandler.active || gaveUp
    animateYPos: !dragHandler.active || gaveUp
    z: dragHandler.active ? 2 : 1
    cursorShape: {
        if (dragHandler.active) return root.resizing ? cursorShape : Qt.ArrowCursor;
        if (resizeMargin < mouseX && mouseX < width - resizeMargin &&
            resizeMargin < mouseY && mouseY < height - resizeMargin) {
            return Qt.ArrowCursor;
        } else {
            if (!root.resizable) return Qt.ArrowCursor;
            const dragIsLeft = mouseX < width / 2
            const dragIsTop = mouseY < height / 2
            if ((dragIsLeft && dragIsTop) || (!dragIsLeft && !dragIsTop)) {
                return Qt.SizeFDiagCursor
            } else {
                return Qt.SizeBDiagCursor
            }
        }
    }

    // Positioning & sizing
    x: placed(persistentStateEntry.x, width, parent?.width ?? 0, middleX)
    y: placed(persistentStateEntry.y, height, parent?.height ?? 0, middleY)
    // saved as -1: the middle of whatever screen it is on
    readonly property real middleX: ((parent?.width ?? 0) - contentColumn.width) / 2 - resizeMargin
    readonly property real middleY: ((parent?.height ?? 0) - contentContainer.height) / 2 - titleBar.implicitHeight + border.border.width - resizeMargin
    // Whole pixels, else it is blurred; and on the screen, also when it was left on a larger one
    function placed(at: real, size: real, room: real, middle: real): int { return Math.round(at === -1 ? middle : room > 0 ? Math.max(0, Math.min(at, room - size)) : at); }
    function followSaved() { // moving and resizing write over these
        contentContainer.implicitWidth = Qt.binding(() => Math.max(root.persistentStateEntry.width, root.minimumWidth));
        contentContainer.implicitHeight = Qt.binding(() => Math.max(root.persistentStateEntry.height, root.minimumHeight));
        root.x = Qt.binding(() => root.placed(root.persistentStateEntry.x, root.width, root.parent?.width ?? 0, root.middleX));
        root.y = Qt.binding(() => root.placed(root.persistentStateEntry.y, root.height, root.parent?.height ?? 0, root.middleY));
    }
    pinned: persistentStateEntry.pinned
    clickthrough: persistentStateEntry.clickthrough
    drag {
        minimumX: 0
        minimumY: 0
        maximumX: root.parent?.width - root.width
        maximumY: root.parent?.height - root.height
    }
    readonly property real presence: actuallyPinned ? 1 : OverlayContext.fade // a pinned one was there before and stays
    opacity: presence * ((GlobalStates.overlayOpen || !clickthrough) ? 1.0 : Config.options.overlay.clickthroughOpacity)

    readonly property real frame: actuallyPinned ? OverlayContext.fade : OverlayContext.present ? 1 : 0 // title and border; the rest fades as a whole

    // Guarded states & registration funcs
    property bool open: Persistent.states.overlay.open
    property bool actuallyPinned: pinned && open
    property bool actuallyClickable: !clickthrough && actuallyPinned && open
    onActuallyPinnedChanged: reportPinnedState();
    onActuallyClickableChanged: reportClickableState();
    function reportPinnedState() {
        OverlayContext.pin(identifier, actuallyPinned);
    }
    function reportClickableState() {
        OverlayContext.registerClickableWidget(contentItem, actuallyClickable);
    }

    // Self-registration with OverlayContext
    Component.onCompleted: {
        reportPinnedState();
        reportClickableState();
    }
    Component.onDestruction: { // closed while pinned: else the overlay's window stays for a widget that is gone
        OverlayContext.pin(identifier, false);
        OverlayContext.registerClickableWidget(contentItem, false);
    }

    Connections {
        target: OverlayContext
        function onRequestCenter(identifier) {
            if (identifier === root.identifier) {
                root.center()
            }
        }
    }

    // Hooks
    // no onCanceled: it comes when the DragHandler takes the pointer over, just before that one is `active`
    onReleased: if (!dragHandler.active) root.resizing = false
    onPressed: (event) => {
        // We're only interested in handling resize here
        root.resizing = false; // left over from a press on the edge without a drag: the next drag of the title resized instead of moving
        // Early returns
        if (!root.resizable) return;
        if (root.resizeMargin < event.x && event.x < root.width - root.resizeMargin &&
            root.resizeMargin < event.y && event.y < root.height - root.resizeMargin) {
            return;
        }
        // Resizing setup
        root.resizing = true;
        root.resizeXDirection = getXResizeDirection(event.x);
        root.resizeYDirection = getYResizeDirection(event.y);
        if (root.resizeYDirection !== 0 && root.resizeXDirection === 0) {
            root.resizeXDirection = event.x < root.width / 2 ? -1 : 1;
        } else if (root.resizeXDirection !== 0 && root.resizeYDirection === 0) {
            root.resizeYDirection = event.y < root.height / 2 ? -1 : 1;
        }
        root.before = Qt.rect(root.x, root.y, contentContainer.width, contentContainer.height);
    }
    property rect before // place and size of the content when the pull began
    function resizeBy(dx: real, dy: real) {
        const least = Math.max(root.minimumWidth, titleBar.implicitWidth - contentContainer.Layout.leftMargin * 2);
        const w = Math.round(Math.max(least, before.width + dx * root.resizeXDirection));
        const h = Math.round(Math.max(root.minimumHeight, before.height + dy * root.resizeYDirection));
        contentContainer.implicitWidth = w;
        contentContainer.implicitHeight = h;
        if (root.resizeXDirection === -1) root.x = before.x + before.width - w; // the other edge stays where it is
        if (root.resizeYDirection === -1) root.y = before.y + before.height - h;
    }
    DragHandler {
        id: dragHandler
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        target: (root.draggable && !root.resizing && !root.gaveUp) ? root : null
        onActiveTranslationChanged: if (active && root.resizing) root.resizeBy(activeTranslation.x, activeTranslation.y)
        onActiveChanged: { // Handle drag release
            if (!active) {
                root.resizing = false;
                if (!root.gaveUp) {
                    root.savePosition();
                    root.followSaved();
                }
                root.gaveUp = false;
            }
        }
        xAxis.minimum: 0
        xAxis.maximum: root.parent?.width - root.width
        yAxis.minimum: 0
        yAxis.maximum: root.parent?.height - root.height
    }
    // Esc while it is moved or resized: it glides back as it was, and the overlay stays open. The hand is empty from then on, until it lets go
    property bool gaveUp: false
    function giveUp() {
        if (!dragHandler.active) return;
        gaveUp = true;
        root.resizing = false;
        root.followSaved();
    }
    WhileHeld { of: root; on: dragHandler.active && !root.gaveUp; cursorShape: root.cursorShape; onGiveUp: root.giveUp() }

    function close() {
        Persistent.states.overlay.open = Persistent.states.overlay.open.filter(type => type !== root.identifier);
    }

    function togglePinned() {
        persistentStateEntry.pinned = !persistentStateEntry.pinned;
    }

    function toggleClickthrough() {
        persistentStateEntry.clickthrough = !persistentStateEntry.clickthrough;
    }

    function savePosition(xPos = root.x, yPos = root.y, width = contentContainer.implicitWidth, height = contentContainer.implicitHeight) {
        persistentStateEntry.x = Math.max(0, Math.round(xPos));
        persistentStateEntry.y = Math.max(0, Math.round(yPos));
        persistentStateEntry.width = Math.round(width);
        persistentStateEntry.height = Math.round(height);
    }

    function center() {
        root.savePosition()
        persistentStateEntry.x = persistentStateEntry.y = -1;
        root.followSaved()
    }

    visible: OverlayContext.present || actuallyPinned
    implicitWidth: contentColumn.implicitWidth + resizeMargin * 2
    implicitHeight: contentColumn.implicitHeight + resizeMargin * 2

    Rectangle {
        id: border
        anchors {
            fill: parent
            margins: root.resizeMargin
        }
        color: ColorUtils.transparentize(Appearance.colors.colLayer1Base, root.fancyBorders ? 1 - root.frame : 1)
        radius: root.radius
        border.color: ColorUtils.transparentize(Appearance.colors.colOutlineVariant, 1 - root.frame)
        border.width: 1

        layer.enabled: OverlayContext.present
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: border.width
                height: border.height
                radius: root.radius
            }
        }

        ColumnLayout {
            id: contentColumn
            z: root.fancyBorders ? 0 : -1
            anchors.fill: parent
            spacing: 0

            // Title bar
            Rectangle {
                id: titleBar
                opacity: root.frame
                Layout.fillWidth: true
                implicitWidth: titleBarRow.implicitWidth + root.padding * 2
                implicitHeight: titleBarRow.implicitHeight + root.padding * 2
                color: root.fancyBorders ? "transparent" : Appearance.colors.colLayer1Base
                
                RowLayout {
                    id: titleBarRow
                    anchors {
                        fill: parent
                        margins: root.padding
                    }
                    spacing: Appearance.spacing.xxs

                    MaterialSymbol {
                        text: root.materialSymbol
                        Layout.leftMargin: Appearance.spacing.s
                        iconSize: 20
                        Layout.alignment: Qt.AlignVCenter
                        Layout.rightMargin: Appearance.spacing.xs
                    }
                    
                    StyledText {
                        Layout.fillWidth: true
                        text: root.title
                        elide: Text.ElideRight
                    }

                    TitlebarButton {
                        visible: root.showCenterButton
                        materialSymbol: "recenter"
                        onClicked: root.center()
                        StyledToolTip {
                            text: Translation.tr("Center")
                        }
                    }

                    TitlebarButton {
                        visible: (root.pinned && root.showClickabilityButton)
                        materialSymbol: "mouse"
                        toggled: !root.clickthrough
                        onClicked: root.toggleClickthrough()
                        StyledToolTip {
                            text: Translation.tr("Clickable when pinned")
                        }
                    }

                    TitlebarButton {
                        materialSymbol: "keep"
                        toggled: root.pinned
                        onClicked: root.togglePinned()
                        StyledToolTip {
                            text: Translation.tr("Pin")
                        }
                    }

                    TitlebarButton {
                        materialSymbol: "close"
                        onClicked: root.close()
                        StyledToolTip {
                            text: Translation.tr("Close")
                        }
                    }
                }
            }

            // Content
            Item {
                id: contentContainer
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: root.fancyBorders ? root.padding : 0
                Layout.topMargin: -border.border.width // A rectangle draws its border inside its bounds: without this the gap is too large
                Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                implicitWidth: Math.max(root.persistentStateEntry.width, root.minimumWidth)
                implicitHeight: Math.max(root.persistentStateEntry.height, root.minimumHeight)
                children: [root.contentItem]
            }
        }
    }


    component TitlebarButton: RippleButton {
        id: titlebarButton
        required property string materialSymbol
        buttonRadius: height / 2
        implicitHeight: contentItem.implicitHeight
        implicitWidth: implicitHeight
        padding: 0

        colBackgroundToggled: Appearance.colors.colSecondaryContainer
        colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
        colRippleToggled: Appearance.colors.colSecondaryContainerActive

        contentItem: Item {
            anchors.centerIn: parent
            implicitWidth: 30
            implicitHeight: 30

            MaterialSymbol {
                id: iconWidget
                anchors.centerIn: parent
                iconSize: 20
                text: titlebarButton.materialSymbol
                fill: titlebarButton.toggled
                color: titlebarButton.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurface
            }
        }
    }
}
