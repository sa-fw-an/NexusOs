pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.widgets

// The pictures of the setup switcher, the keyboard and the pointer. The columns are chosen so that every setup is seen at
// once, as large as possible; only when they would get too small does the list scroll.
FocusScope {
    id: root
    property real fade: 1
    property real shift: 0
    property bool active: true
    signal chosen(id: string)
    signal closed()

    readonly property var setups: [{ id: Setups.base, name: "NexusOS", about: Translation.tr("The standard desktop") }].concat(Setups.list)
    property int current: Math.max(0, root.setups.findIndex(s => s.id === Setups.current))

    readonly property real gap: Appearance.spacing.xl
    readonly property real labelHeight: Appearance.font.pixelSize.large + Appearance.spacing.l
    readonly property real roomW: root.width - 2 * Math.max(Appearance.spacing.xl, root.width * 0.06)
    readonly property real roomH: root.height - heading.height - about.height - 2 * Appearance.spacing.xl - 2 * Math.max(Appearance.spacing.xl, root.height * 0.05)
    readonly property real smallest: 240
    readonly property var fit: {
        const n = root.setups.length;
        let best = { columns: 1, w: 0 };
        for (let c = 1; c <= Math.min(n, 8); c++) {
            const rows = Math.ceil(n / c);
            const w = Math.min(560, (root.roomW + root.gap) / c - root.gap, ((root.roomH + root.gap) / rows - root.gap - root.labelHeight) * 16 / 9);
            if (w > best.w) best = { columns: c, w: Math.floor(w) };
        }
        if (best.w >= root.smallest) return best;
        const c = Math.max(1, Math.floor((root.roomW + root.gap) / (root.smallest + root.gap)));
        return { columns: c, w: Math.floor((root.roomW + root.gap) / c - root.gap) };
    }
    readonly property real cardW: root.fit.w
    readonly property real cardH: Math.round(root.cardW * 9 / 16) + root.labelHeight
    function rowTop(i: int): real { return Math.floor(i / root.fit.columns) * (root.cardH + root.gap); }

    function select(i: int): void { root.current = Math.max(0, Math.min(root.setups.length - 1, i)); }
    function step(d: int): void { root.current = (root.current + d + root.setups.length) % root.setups.length; }
    function stepRow(d: int): void {
        const to = root.current + d * root.fit.columns, n = root.setups.length;
        if (to >= 0 && to < n) root.current = to;
        else if (d > 0 && Math.floor(root.current / root.fit.columns) < Math.floor((n - 1) / root.fit.columns)) root.current = n - 1;
    }
    function pick(i: int): void {
        const s = root.setups[i];
        if (!root.active || !s) return;
        if (s.id === Setups.current) root.closed(); else root.chosen(s.id);
    }

    // only a pointer that moves selects: not one that happens to be there, nor the list gliding by under it
    property var pointer: null
    function moved(at: point): bool {
        const was = root.pointer;
        if (was && Math.abs(at.x - was.x) + Math.abs(at.y - was.y) < 3) return false;
        root.pointer = at;
        return was !== null;
    }

    // the first letters of a name; the same letter again goes on to the next one
    property string typed: ""
    Timer { id: typing; interval: 900; onTriggered: root.typed = "" }
    function type(t: string): void {
        const again = root.typed !== "" && [...root.typed].every(c => c === t);
        root.typed = again ? t : root.typed + t;
        typing.restart();
        const n = root.setups.length, from = root.current + (root.typed.length === 1 ? 1 : 0);
        for (const starts of [s => s.startsWith(root.typed), s => s.includes(" " + root.typed)])
            for (let k = 0; k < n; k++)
                if (starts(root.setups[(from + k) % n].name.toLowerCase())) { root.current = (from + k) % n; return; }
    }

    focus: true
    Keys.onPressed: event => {
        if (!root.active) return;
        const plain = !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier));
        switch (event.key) {
        case Qt.Key_Escape: root.closed(); break;
        case Qt.Key_Left: case Qt.Key_Backtab: root.step(-1); break;
        case Qt.Key_Right: case Qt.Key_Tab: root.step(1); break;
        case Qt.Key_Up: root.stepRow(-1); break;
        case Qt.Key_Down: root.stepRow(1); break;
        case Qt.Key_Home: root.select(0); break;
        case Qt.Key_End: root.select(root.setups.length - 1); break;
        case Qt.Key_Return: case Qt.Key_Enter: if (!event.isAutoRepeat) root.pick(root.current); break;
        case Qt.Key_Space:
            if (root.typed !== "") root.type(" ");
            else if (!event.isAutoRepeat) root.pick(root.current);
            break;
        default:
            if (!plain || !/^[^\s\x00-\x1f\x7f]+$/.test(event.text)) return;
            root.type(event.text.toLowerCase());
        }
        event.accepted = true;
    }

    Rectangle {
        anchors.fill: parent
        color: ColorUtils.applyAlpha(Appearance.m3colors.m3background, 0.86)
        opacity: root.fade
    }
    MouseArea {
        anchors.fill: parent
        onClicked: root.closed()
    }
    WheelHandler {
        property real turned: 0
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        orientation: Qt.Vertical
        onWheel: event => {
            turned += event.angleDelta.y;
            const n = Math.trunc(turned / 120);
            if (n === 0) return;
            turned -= n * 120;
            root.select(root.current - n);
        }
    }

    Item {
        id: stage
        anchors.centerIn: parent
        width: root.fit.columns * (root.cardW + root.gap) - root.gap
        height: heading.height + about.height + view.height + 2 * Appearance.spacing.xl
        opacity: root.fade

        StyledText {
            id: heading
            anchors.horizontalCenter: parent.horizontalCenter
            transform: Translate { y: 12 * root.shift }
            text: Translation.tr("Choose a setup")
            font.family: Appearance.font.family.title
            font.pixelSize: Appearance.font.pixelSize.display
            font.variableAxes: Appearance.font.variableAxes.title
            color: Appearance.colors.colOnLayer0
        }
        Flickable {
            id: view
            readonly property real edge: Appearance.spacing.s // room for the ring
            y: heading.height + Appearance.spacing.xl - edge
            x: -edge
            width: parent.width + 2 * edge
            height: Math.min(contentHeight, root.roomH + 2 * edge)
            contentWidth: width
            contentHeight: root.rowTop(root.setups.length - 1) + root.cardH + 2 * edge
            interactive: contentHeight > height + 1
            clip: interactive
            boundsBehavior: Flickable.StopAtBounds
            function show(slow: bool): void {
                const y = root.rowTop(root.current), to = Math.max(0, Math.min(contentHeight - height, contentY > y ? y : Math.max(contentY, y + root.cardH + 2 * edge - height)));
                glide.stop();
                if (to === contentY) return;
                if (!slow) { contentY = to; return; }
                glide.to = to;
                glide.start();
            }
            Anim { id: glide; target: view; property: "contentY"; type: Anim.StandardSmall }
            onMovementStarted: glide.stop()
            Connections {
                target: root
                function onCurrentChanged() { view.show(true); }
            }
            onHeightChanged: Qt.callLater(show, false)
            onContentHeightChanged: Qt.callLater(show, false)

            MouseArea {
                width: view.contentWidth
                height: view.contentHeight
                onClicked: root.closed()
            }
            Repeater {
                model: root.setups
                delegate: SwitcherCard {
                    id: card
                    required property var modelData
                    required property int index
                    readonly property int row: Math.floor(card.index / root.fit.columns)
                    // the last row is centred
                    readonly property int inRow: Math.min(root.fit.columns, root.setups.length - card.row * root.fit.columns)
                    setup: card.modelData
                    selected: root.current === card.index
                    x: view.edge + (card.index % root.fit.columns) * (root.cardW + root.gap) + (root.fit.columns - card.inRow) * (root.cardW + root.gap) / 2
                    y: view.edge + root.rowTop(card.index)
                    width: root.cardW
                    height: root.cardH
                    transform: Translate { y: (16 + 12 * card.row) * root.shift }
                    onPointed: at => { if (root.moved(at)) root.current = card.index; }
                    onPicked: { root.current = card.index; root.pick(card.index); }
                }
            }
        }
        StyledText {
            id: about
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            transform: Translate { y: 12 * root.shift }
            width: Math.min(root.roomW, 960)
            height: 2 * Math.ceil(metrics.lineSpacing)
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignTop
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            text: root.setups[root.current]?.about ?? ""
            color: Appearance.colors.colOnLayer0
            FontMetrics { id: metrics; font: about.font }
        }
    }
}
