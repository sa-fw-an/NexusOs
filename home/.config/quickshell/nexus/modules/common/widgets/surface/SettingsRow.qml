import qs.modules.common.widgets.states
import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// One row inside a SettingsGroup: label (and optional description) on the left, control on the right.
FocusScope {
    id: root
    // (DMS dux-qml-common DFab / SettingsDropdownRow: every control names itself for AT-SPI / Orca)
    Accessible.role: root.clickable ? Accessible.Button : Accessible.StaticText
    Accessible.name: root.title
    Accessible.description: root.subtitle
    Accessible.focusable: root.clickable
    Accessible.onPressAction: if (root.clickable) root.clicked()
    property string title: ""
    property string subtitle: ""
    property bool clickable: false
    property bool showChevron: false
    property bool dimmed: !root.enabled
    property real minHeight: 56
    property bool showBelow: true
    property bool wrapTitle: false // names from outside: show them whole instead of cutting them
    // optional (used outside Settings, e.g. the Dashboard pickers): leading icon, row tint, text colours
    property string icon: ""
    property color iconColor: Appearance.colors.colOnLayer1
    property color tint: "transparent"
    property color titleColor: Appearance.colors.colOnLayer1
    property color subtitleColor: Appearance.colors.colSubtext
    default property alias control: controlSlot.data
    property alias belowContent: belowSlot.data
    readonly property bool isSettingsRow: true
    property bool highlighted: false // Settings search: flashes the focus ring on the row it jumped to
    signal clicked()

    Layout.fillWidth: true
    implicitHeight: Math.max(root.minHeight, content.implicitHeight + 20)
    activeFocusOnTab: root.clickable

    // after DMS FadePresence: a row that shows up after the page has settled (an error, a device, a
    // "searching" row) fades its content in while SettingsGroup grows the card. Rows present at page load don't.
    // `appear` is our own multiplier, so callers' opacity / dimmed bindings stay intact.
    property real appear: 1
    property bool _settled: false
    // as properties: the default property is the row's control slot, which takes items ("Cannot find member data")
    readonly property Timer _settleTimer: Timer { interval: 600; running: true; onTriggered: root._settled = true }
    onVisibleChanged: {
        if (root.visible && root._settled) {
            root.appear = 0;
            root._appearAnim.restart();
        }
    }
    readonly property Anim _appearAnim: Anim { target: root; property: "appear"; to: 1; type: Anim.DefaultEffects }

    // by position: rows made by a Repeater arrive after the others, so "first child" would be decided too early
    readonly property bool firstInGroup: root.y < 2
    readonly property bool lastInGroup: root.y + root.height > (root.parent?.height ?? 0) - 2
    readonly property real cornerRadius: Appearance.rounding.card

    // the ring is the row's own keyboard focus: not when a control inside it has focus (that control draws
    // its own ring: two rings before) and not after a mouse click (Qt visualFocus / macOS: keyboard focus only)
    property bool pointerFocus: false
    onActiveFocusChanged: if (!root.activeFocus) root.pointerFocus = false
    readonly property bool ownFocus: root.activeFocus && root.Window.activeFocusItem === root && !root.pointerFocus

    Keys.onPressed: event => {
        root.pointerFocus = false;
        if (root.clickable && (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
            if (!event.isAutoRepeat) root.clicked();
            event.accepted = true;
        }
    }

    Rectangle { // tint (selected / armed state); transparent by default
        anchors.fill: parent
        anchors.margins: 1
        visible: root.tint.a > 0
        color: root.tint
        topLeftRadius: root.firstInGroup ? root.cornerRadius - 1 : 0
        topRightRadius: root.firstInGroup ? root.cornerRadius - 1 : 0
        bottomLeftRadius: root.lastInGroup ? root.cornerRadius - 1 : 0
        bottomRightRadius: root.lastInGroup ? root.cornerRadius - 1 : 0
        Behavior on color {
            CAnim { baseDuration: Appearance.animation.motion.fastEffects }
        }
    }

    HoverLayer { // hover / press feedback (shared layer, FastEffects)
        anchors.fill: parent
        anchors.margins: 1
        visible: root.clickable && root.enabled
        hovered: mouseArea.containsMouse
        pressed: mouseArea.pressed
        topLeftRadius: root.firstInGroup ? root.cornerRadius - 1 : 0
        topRightRadius: root.firstInGroup ? root.cornerRadius - 1 : 0
        bottomLeftRadius: root.lastInGroup ? root.cornerRadius - 1 : 0
        bottomRightRadius: root.lastInGroup ? root.cornerRadius - 1 : 0
    }

    Rectangle { // keyboard focus ring
        anchors.fill: parent
        anchors.margins: Appearance.spacing.xxs
        visible: root.ownFocus || root.highlighted
        color: "transparent"
        border.width: 2
        border.color: Appearance.colors.colFocus
        radius: root.cornerRadius - 2
    }

    Rectangle { // separator
        visible: !root.firstInGroup
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            leftMargin: Appearance.spacing.l
            rightMargin: Appearance.spacing.l
        }
        height: 1
        // Terminal style (boxFrames): a dotted rule in the accent colour (tiled 1x4 px dot, no per-frame cost)
        color: Appearance.style.boxFrames ? "transparent" : Appearance.colors.colSeparator
        Image {
            anchors.fill: parent
            visible: Appearance.style.boxFrames
            fillMode: Image.Tile
            smooth: false
            source: visible ? "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='4' height='1'><rect width='1' height='1' fill='%23" + Appearance.colors.colOutlineVariant.toString().slice(-6) + "'/></svg>" : ""
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        enabled: root.clickable && root.enabled
        hoverEnabled: true
        cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            root.pointerFocus = true;
            root.forceActiveFocus();
            root.clicked();
        }
    }

    ColumnLayout {
        id: content
        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
            leftMargin: Appearance.spacing.l
            rightMargin: Appearance.spacing.l
        }
        spacing: Appearance.spacing.s
        opacity: root.appear

        GridLayout {
            id: line
            // a control that would leave the words less than 200 px goes below them (AdwPreferencesRow in a narrow window)
            readonly property bool stacked: titleColumn.visible && width > 0 && controlSlot.implicitWidth > 0
                && width - controlSlot.implicitWidth - columnSpacing - (root.icon.length > 0 ? 32 : 0) - (root.showChevron ? 36 : 0) < Math.min(Appearance.room(200), titleColumn.implicitWidth)
            Layout.fillWidth: true
            visible: root.title.length > 0 || root.subtitle.length > 0 || controlSlot.children.length > 0
            columnSpacing: Appearance.spacing.l
            rowSpacing: Appearance.spacing.s
            MaterialSymbol {
                visible: root.icon.length > 0
                Layout.row: 0
                Layout.column: 0
                Layout.rightMargin: -4
                text: root.icon
                iconSize: 20
                opacity: root.dimmed ? 0.6 : 1
                color: root.iconColor
            }
            ColumnLayout {
                id: titleColumn
                Layout.row: 0
                Layout.column: 1
                Layout.fillWidth: true
                spacing: Appearance.spacing.xxs
                visible: root.title.length > 0 || root.subtitle.length > 0
                StyledText {
                    Layout.fillWidth: true
                    visible: root.title.length > 0
                    text: root.title
                    textFormat: Text.PlainText // names from outside (networks, devices) are never markup
                    elide: root.wrapTitle ? Text.ElideNone : Text.ElideRight
                    wrapMode: root.wrapTitle ? Text.Wrap : Text.NoWrap
                    font.pixelSize: Appearance.font.pixelSize.small
                    // dimmed: the control fades, the words stay readable (5:1 or better in both modes; 0.45 opacity gave 2:1)
                    color: root.dimmed ? root.subtitleColor : root.titleColor
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: root.subtitle.length > 0
                    text: root.subtitle
                    wrapMode: Text.Wrap
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: root.subtitleColor
                }
            }
            RowLayout {
                id: controlSlot
                Layout.row: line.stacked ? 1 : 0
                Layout.column: line.stacked ? 1 : 2
                Layout.maximumWidth: titleColumn.visible ? line.width : -1
                opacity: root.dimmed ? 0.6 : 1
                Layout.fillWidth: !titleColumn.visible
                Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                spacing: Appearance.spacing.s
            }
            MaterialSymbol {
                visible: root.showChevron
                Layout.row: 0
                Layout.column: 3
                text: root.LayoutMirroring.enabled ? "chevron_left" : "chevron_right"
                opacity: root.dimmed ? 0.6 : 1
                iconSize: 20
                color: Appearance.colors.colSubtext
            }
        }
        ColumnLayout {
            id: belowSlot
            opacity: root.dimmed ? 0.6 : 1
            Layout.fillWidth: true
            visible: children.length > 0 && root.showBelow
            spacing: Appearance.spacing.s
        }
    }
}
