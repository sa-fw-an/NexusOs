pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts

/**
 * Dock context menu, drawn inside the dock surface in the shell's menu style.
 * entries: [{ text, action, enabled?, checked? } | { separator: true }]
 */
Item {
    id: menu
    property bool open: false
    property var entries: []
    // Reserve the check column for every row when any row can be checked
    readonly property bool checkColumn: entries.some(e => e.checked !== undefined)
    property real anchorX: 0
    property real bottomY: 0
    // keyboard row (GTK / Qt menus): arrows move over enabled rows, Return / Enter / Space activate
    property int current: -1
    function step(d) {
        const n = entries.length;
        let i = current < 0 ? (d > 0 ? -1 : 0) : current;
        for (let k = 0; k < n; k++) {
            i = (i + d + n) % n;
            const e = entries[i];
            if (!e.separator && (e.enabled ?? true)) { current = i; return; }
        }
    }
    function activateCurrent() {
        const e = entries[current];
        if (!e || e.separator || !(e.enabled ?? true)) return;
        close();
        e.action?.();
    }
    Keys.onUpPressed: step(-1)
    Keys.onDownPressed: step(1)
    Keys.onTabPressed: step(1)
    Keys.onBacktabPressed: step(-1)
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Home) { current = -1; step(1); event.accepted = true; }
        else if (event.key === Qt.Key_End) { current = -1; step(-1); event.accepted = true; }
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { activateCurrent(); event.accepted = true; }
    }

    function show(list, ax, by) {
        current = -1;
        entries = list;
        anchorX = ax;
        bottomY = by;
        open = true;
        forceActiveFocus();
    }
    function close() {
        open = false;
    }

    width: box.width
    height: box.height
    x: Math.round(Math.max(8, Math.min((parent?.width ?? 0) - width - 8, anchorX - width / 2)))
    y: Math.round(bottomY - height)
    focus: open
    Keys.onEscapePressed: close()

    opacity: open ? 1 : 0
    visible: opacity > 0
    Behavior on opacity {
        Anim { type: Anim.FastEffects; baseDuration: menu.open ? 150 : 110 }
    }
    transform: Scale {
        origin.x: menu.anchorX - menu.x
        origin.y: menu.height
        xScale: 0.94 + 0.06 * menu.opacity
        yScale: 0.94 + 0.06 * menu.opacity
    }

    StyledRectangularShadow {
        target: box
    }

    Rectangle {
        id: box
        readonly property real padding: Appearance.spacing.xs
        width: Math.max(200, column.implicitWidth + padding * 2)
        height: column.implicitHeight + padding * 2
        color: Appearance.colors.colLayer0
        radius: Appearance.rounding.windowRounding
        border.width: 1
        border.color: Appearance.colors.colLayer0Border

        ColumnLayout {
            id: column
            spacing: 0
            anchors {
                fill: parent
                margins: box.padding
            }

            Repeater {
                model: menu.entries
                delegate: Item {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property bool isSeparator: modelData.separator === true
                    Layout.fillWidth: true
                    implicitHeight: isSeparator ? 8 : 34
                    implicitWidth: isSeparator ? 0 : Math.min(360, label.implicitWidth + 24 + (menu.checkColumn ? 24 : 0))

                    Rectangle { // the keyboard row
                        visible: !entry.isSeparator && menu.current === entry.index
                        anchors.fill: parent
                        radius: box.radius - box.padding
                        color: Appearance.colors.colLayer1Hover
                    }

                    Rectangle {
                        visible: entry.isSeparator
                        anchors.verticalCenter: parent.verticalCenter
                        x: 8
                        width: parent.width - 16
                        height: 1
                        color: Appearance.colors.colOutlineVariant
                    }

                    RippleButton {
                        visible: !entry.isSeparator
                        anchors.fill: parent
                        enabled: entry.modelData.enabled ?? true
                        buttonRadius: box.radius - box.padding
                        colBackground: ColorUtils.transparentize(Appearance.colors.colLayer0)
                        releaseAction: () => {
                            menu.close();
                            entry.modelData.action?.();
                        }
                        contentItem: Item {
                            MaterialSymbol {
                                id: check
                                visible: entry.modelData.checked === true
                                anchors.left: parent.left
                                anchors.leftMargin: Appearance.spacing.s
                                anchors.verticalCenter: parent.verticalCenter
                                text: "check"
                                iconSize: 16
                                color: Appearance.colors.colOnLayer0
                            }
                            StyledText {
                                id: label
                                anchors.left: parent.left
                                anchors.leftMargin: 12 + (menu.checkColumn ? 24 : 0)
                                anchors.right: parent.right
                                anchors.rightMargin: Appearance.spacing.m
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideRight
                                text: entry.modelData.text ?? ""
                                color: Appearance.colors.colOnLayer0
                            }
                        }
                    }
                }
            }
        }
    }
}
