pragma ComponentBehavior: Bound

import QtQuick

// The search field with the glyph and the name of the list it searches. Also the handle that drags the panel
Item {
    id: field
    required property var spot
    required property var win          // the window, the panel in it, and what the panel shows
    required property Item panel
    required property Item content
    readonly property alias text: input
    readonly property alias drag: dragArea
    width: parent.width
    height: field.spot.fieldHeight

    // Settings text field: filled colLayer1, radius verysmall, primary outline while focused
    Rectangle {
        id: fieldBox
        x: 8
        width: parent.width - 16
        height: Tokens.size.field + 2
        anchors.verticalCenter: parent.verticalCenter
        radius: Tokens.radius.verysmall
        color: Tokens.colLayer1
        border.width: input.activeFocus ? 2 : 1
        border.color: input.activeFocus ? Tokens.colPrimary : Qt.alpha(Tokens.colOutlineVariant, 0.9)
    }

    // drag the panel by its search field (1:1 with the pointer, scene coords so the moving
    // panel doesn't feed back); a plain click places the text cursor; double-click re-centres
    MouseArea {
        id: dragArea
        anchors.fill: parent
        z: 10
        property real px: 0
        property real py: 0
        property real sx: 0
        property real sy: 0
        property real wasX: -1
        property real wasY: -1
        property bool dragging: false
        property bool gaveUp: false   // until the next press of the left button
        // Esc, a right click or a lost pointer: the panel goes back to where it was taken
        function giveUp() {
            if (!dragging) return
            dragging = false; gaveUp = true
            if (Tokens.reduceMotion) atHome(); else glideBack.start()
        }
        function atHome() { field.spot.posX = wasX; field.spot.posY = wasY }
        ParallelAnimation {
            id: glideBack // not `home`: an id hides the property of that name, and every path built with it was wrong
            Anim { target: field.spot; property: "posX"; to: dragArea.sx; type: Anim.StandardSmall; baseDuration: 150 }
            Anim { target: field.spot; property: "posY"; to: dragArea.sy; type: Anim.StandardSmall; baseDuration: 150 }
            onFinished: dragArea.atHome()
        }
        onCanceled: giveUp()
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: dragging ? Qt.ClosedHandCursor : Qt.ArrowCursor
        onPressed: m => {
            if (m.button === Qt.RightButton) {
                if (dragging || (gaveUp && (pressedButtons & Qt.LeftButton))) { giveUp(); return }
                const c = mapToItem(field.content, m.x, m.y)
                field.spot.menuX = Math.min(c.x, field.spot.panelWidth - 196); field.spot.menuY = c.y
                field.spot.fieldMenu = true
                return
            }
            if (glideBack.running) { glideBack.stop(); atHome() }
            const p = mapToItem(null, m.x, m.y)
            px = p.x; py = p.y; sx = field.panel.x; sy = field.panel.y
            wasX = field.spot.posX; wasY = field.spot.posY
            dragging = false; gaveUp = false
            input.forceActiveFocus()
        }
        onPositionChanged: m => {
            if (gaveUp || !pressed || !(pressedButtons & Qt.LeftButton)) return
            const p = mapToItem(null, m.x, m.y)
            const dx = p.x - px, dy = p.y - py
            if (!dragging && Math.abs(dx) + Math.abs(dy) < 4) return
            dragging = true
            field.spot.posX = Math.max(8, Math.min(field.win.width - field.panel.width - 8, sx + dx))
            field.spot.posY = Math.max(8, Math.min(field.win.height - field.panel.height - 8, sy + dy))
        }
        onReleased: m => {
            if (m.button === Qt.RightButton || gaveUp) return
            if (dragging) field.spot.savePosition(field.panel.x, field.panel.y)
            else if (input.text.length) {
                const q = mapToItem(input, m.x, m.y)
                input.cursorPosition = input.positionAt(q.x, q.y)
            }
            dragging = false
        }
        onDoubleClicked: field.spot.resetPosition()
    }

    Text {
        id: glass
        anchors.left: fieldBox.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: field.spot.modeInfo[field.spot.mode]?.glyph ?? "search"
        font.family: Tokens.font.icon
        font.pixelSize: Tokens.iconSize.small
        color: field.spot.mode ? field.spot.cAccent : field.spot.cDim
    }

    // active provider ("Clipboard History", …): Backspace on an empty field leaves it
    Rectangle {
        id: modeChip
        anchors.left: glass.right
        anchors.leftMargin: field.spot.mode ? 10 : 0
        anchors.verticalCenter: parent.verticalCenter
        width: field.spot.mode ? chipText.implicitWidth + 18 : 0
        height: fieldBox.height - 12
        radius: Tokens.radius.unsharpenmore
        visible: width > 0
        clip: true
        color: field.spot.cSel
        Behavior on width { enabled: field.spot.animateHeight; Anim { type: Anim.StandardSmall } }
        Text {
            id: chipText
            anchors.centerIn: parent
            readonly property string name: field.spot.mode === "out" ? field.spot.outTitle : (field.spot.modeInfo[field.spot.mode]?.name ?? "")
            property string last: ""
            onNameChanged: if (field.spot.mode) last = name
            text: field.spot.mode ? name : last     // the word it had, while the chip closes
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie; font.weight: Font.Medium
            color: field.spot.cSelText
        }
    }

    TextInput {
        id: input
        anchors.left: modeChip.right
        anchors.leftMargin: field.spot.mode ? 8 : 10
        anchors.right: fieldBox.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        font.family: Tokens.font.main
        font.pixelSize: Tokens.pixelSize.large
        font.weight: Font.Normal
        color: field.spot.cText
        selectionColor: Tokens.colPrimary
        selectedTextColor: Tokens.colOnPrimary
        selectByMouse: false
        clip: true
        focus: true
        onTextEdited: field.spot.onQueryEdited(text)
        // Orca met an unnamed text field and never heard the results (focus stays here while
        // arrows move the selection). Named, and the selected result is announced (GNOME Shell search
        // reads the selected result the same way)
        Accessible.role: Accessible.EditableText
        Accessible.name: field.spot.mode ? "Search, " + (field.spot.modeInfo[field.spot.mode]?.name ?? "") : "Search"
        Accessible.description: "Up and Down choose a result, Enter opens it, Control K lists its actions"
        readonly property string a11yCur: field.spot.cur ? [field.spot.cur.title, field.spot.cur.subtitle].filter(s => !!s).join(", ") : ""
        onA11yCurChanged: if (a11yCur.length > 0) Accessible.announce(a11yCur)
        readonly property string a11yAct: field.spot.actionsOpen ? (field.spot.actionList[field.spot.actionSel]?.label ?? "")
            : field.spot.menuEntry || field.spot.fieldMenu ? (field.spot.menuItems()[field.spot.menuSel]?.text ?? "")
            : field.spot.appsMode && field.spot.gridSel >= 0 ? (field.spot.entryAt(field.spot.gridSel)?.name ?? "") : ""
        onA11yActChanged: if (a11yAct.length > 0) Accessible.announce(a11yAct)

        Text {
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            text: ({ "": "Search apps, files and commands  ·  = math  ·  : emoji", cmds: "Search commands", clip: field.spot.snipDraft ? "Name of the snippet" : "Search clipboard", emoji: "Search emoji", win: "Search open windows",
                     tr: "Text to translate  (:de for German)", calc: "5 km to mi, 10 usd to eur, time in tokyo", files: "File or folder name",
                     svc: "Filter services", out: field.spot.outMarkdown ? "" : "Filter the lines" })[field.spot.mode] ?? ""
            font: input.font
            elide: Text.ElideRight
            color: Tokens.colSubtext
            visible: input.text.length === 0
        }

        Keys.onPressed: event => field.spot.handleKey(event)
    }
}
