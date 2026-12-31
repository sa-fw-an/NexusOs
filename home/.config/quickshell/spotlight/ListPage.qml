pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects

// the page with a list: results, clipboard, windows, files, commands, services, and the text a command answered with
Item {
    id: listWrap
    required property var spot
    required property var model
    readonly property alias view: list
    readonly property alias document: detailPane.document
    y: listWrap.spot.fieldHeight + 1
    x: listWrap.spot.railShown ? listWrap.spot.railW : 8
    width: parent.width - x - 8
    // when results overflow, the list ends on a whole row (never a half-cut row); the rest scrolls
    // behind a soft bottom fade with a scroll bar
    readonly property bool overflow: list.contentHeight + 12 > listWrap.spot.maxListHeight
    property real fitH: listWrap.spot.maxListHeight
    function updateFit() {
        let best = 0
        for (let i = 0; i < list.count; i++) {
            const d = list.itemAtIndex(i)
            if (!d) break
            const b = d.y + d.height - list.originY
            if (b + 12 > listWrap.spot.maxListHeight) break
            best = b
        }
        fitH = best > 0 ? best + 12 : listWrap.spot.maxListHeight
    }
    Connections {
        target: list
        function onContentHeightChanged() { Qt.callLater(listWrap.updateFit) }
        function onCountChanged() { Qt.callLater(listWrap.updateFit) }
    }
    // while somebody types the panel only grows; it takes its new, smaller size once, when the typing pauses
    property real keptH: 0
    onWantHChanged: if (wantH >= keptH) keptH = wantH; else keep.restart()
    Timer { id: keep; interval: 700; onTriggered: listWrap.keptH = listWrap.wantH }
    Connections {
        target: listWrap.spot
        function onQueryChanged() { if (listWrap.spot.query) keep.restart(); else listWrap.keptH = listWrap.wantH }
        function onModeChanged() { listWrap.keptH = listWrap.wantH }
    }
    height: listWrap.spot.mode === "" && listWrap.spot.query && listWrap.spot.animateHeight ? Math.max(wantH, keptH) : wantH
    readonly property real wantH: listWrap.spot.emptyView ? Math.max(listWrap.spot.railShown ? listWrap.spot.railMinH : 0, emptyCol.implicitHeight + 48)
          : listWrap.spot.detailMode ? listWrap.spot.modeListHeight
          : Math.max(listWrap.spot.railShown ? listWrap.spot.railMinH : 0, overflow ? fitH : list.contentHeight + 12)
    visible: listWrap.spot.view === "list"

    Column {
        id: emptyCol
        anchors.centerIn: parent
        width: parent.width - 48
        spacing: 6
        visible: listWrap.spot.emptyView
        readonly property var it: listWrap.spot.emptyView ? listWrap.spot.items[0] : null
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: emptyCol.it?.glyph || "info"
            font.family: Tokens.font.icon; font.pixelSize: Tokens.iconSize.large * 2
            color: Tokens.colSubtext
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: emptyCol.it?.title ?? ""
            textFormat: Text.PlainText
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.small; font.weight: Font.Medium
            color: Tokens.colOnLayer1
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            visible: text.length > 0
            text: emptyCol.it?.hint ?? ""
            textFormat: Text.PlainText
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
            color: Tokens.colSubtext
        }
    }

    ListView {
        id: list
        Accessible.role: Accessible.List
        Accessible.name: "Results"
        visible: !listWrap.spot.emptyView
        anchors.fill: parent
        anchors.topMargin: 4
        anchors.bottomMargin: 8
        anchors.leftMargin: 8
        anchors.rightMargin: listWrap.spot.detailMode ? Math.round(parent.width * 0.42) : 8
        Behavior on anchors.rightMargin { enabled: listWrap.spot.animateHeight; Anim { type: Anim.StandardSmall } }
        model: listWrap.model
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        currentIndex: -1
        // soft fade where rows continue above / below (only while the list overflows)
        layer.enabled: list.contentHeight > list.height + 1
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: listMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
        highlightFollowsCurrentItem: true
        highlightMoveDuration: listWrap.spot.selAnim ? Tokens.ms(Tokens.motion.fastEffects) : 0
        highlightResizeDuration: listWrap.spot.selAnim ? Tokens.ms(Tokens.motion.fastEffects) : 0
        highlightMoveVelocity: -1
        highlightResizeVelocity: -1
        highlight: Rectangle {
            radius: Tokens.radius.verysmall
            color: listWrap.spot.cSel
            visible: list.currentIndex >= 0 && listWrap.spot.cur?.kind !== "info"
        }
        // no `add` transition: the view keeps the place a row had when its transition began, so a header
        // that changed in the same pass left two rows on top of each other. New rows fade in by themselves (rowIn)
        section.property: "section"
        section.delegate: Item {
            required property string section
            Accessible.role: Accessible.Heading
            Accessible.name: section === "Top Hit" ? "Top hit" : section
            Accessible.ignored: section.length === 0
            width: ListView.view.width
            height: section.length ? listWrap.spot.headerHeight : 6
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 5
                text: parent.section === "Top Hit" ? "Top hit" : parent.section // sentence case (the id stays "Top Hit")
                textFormat: Text.PlainText
                font.family: Tokens.font.main        // SettingsGroup title
                font.pixelSize: Tokens.pixelSize.small
                font.weight: Font.DemiBold
                color: Tokens.colOnLayer1
            }
        }

        delegate: ResultRow { spot: listWrap.spot; view: list }
    }

    Item {
        id: listMask
        anchors.fill: list
        visible: false
        layer.enabled: list.layer.enabled
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: list.atYBeginning ? "black" : "transparent" }
                GradientStop { position: Math.min(0.2, 22 / Math.max(1, listMask.height)); color: "black" }
                GradientStop { position: Math.max(0.8, 1 - 30 / Math.max(1, listMask.height)); color: "black" }
                GradientStop { position: 1; color: list.atYEnd ? "black" : "transparent" }
            }
        }
    }
    Rectangle {      // scroll bar
        visible: list.contentHeight > list.height + 1
        x: list.x + list.width + 2
        y: list.y + list.visibleArea.yPosition * list.height
        width: 3
        height: Math.max(24, list.visibleArea.heightRatio * list.height)
        radius: width / 2
        color: Qt.alpha(Tokens.colSubtext, 0.6)
    }

    DetailPane { id: detailPane; spot: listWrap.spot }
}
