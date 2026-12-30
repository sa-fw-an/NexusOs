import qs
import qs.services
import qs.services.assistant
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

// Chat with a local agent, in the left sidebar (services/assistant/Assistant.qml).
Item {
    id: root
    property var scopeRoot: null
    property bool history: false
    readonly property var agent: Assistant.agent

    function focusInput() { if (!root.history) input.forceActiveFocus(); }
    function send() { if (Assistant.ask(input.text)) { input.clear(); list.follow = true; } }
    onFocusChanged: if (root.focus) root.focusInput()
    onHistoryChanged: root.focusInput()
    Connections {
        target: GlobalStates
        function onSidebarLeftOpenChanged() { if (GlobalStates.sidebarLeftOpen) { root.history = false; root.focusInput(); } }
    }
    Component.onCompleted: Qt.callLater(root.focusInput)
    readonly property Item focused: root.Window.activeFocusItem
    function holds(outer, item) {
        while (item && item !== outer) item = item.parent;
        return item === outer;
    }
    // Tab at either end of the panel: round to the other one. What is around the panel gives the focus back to the item
    // that had it last, so Tab stood still there.
    function step(back) {
        let i = root.focused;
        for (let n = 0; i && n < 200; n++) {
            i = i.nextItemInFocusChain(!back);
            if (i === root.focused) return;
            if (i && root.holds(root, i) && !root.holds(i, input)) break;
            if (i === input) break;
        }
        i?.forceActiveFocus(back ? Qt.BacktabFocusReason : Qt.TabFocusReason);
    }
    onFocusedChanged: {
        // the button that had the focus went away with its entry: back to the text box, or typing goes nowhere
        if (GlobalStates.sidebarLeftOpen && !root.history && (!root.focused || root.focused !== input && root.holds(root.focused, input))) Qt.callLater(root.focusInput);
        // an entry of the chat that gets the focus is scrolled into sight
        if (!root.focused || !root.holds(list.contentItem, root.focused)) return;
        const y = root.focused.mapToItem(list, 0, 0).y, pad = Appearance.spacing.s;
        const by = y < pad ? y - pad : Math.max(0, Math.min(y - pad, y + root.focused.height + pad - list.height));
        if (by === 0) return;
        list.follow = false;
        list.contentY += by;
    }
    Connections { // what asked again ("Try again", a quick prompt) is gone: on to the text box
        target: Assistant
        function onTurnChanged() { if (Assistant.turn && !input.activeFocus) root.focusInput(); }
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape && root.history) { root.history = false; event.accepted = true; }
        else if (event.modifiers === Qt.ControlModifier && event.key === Qt.Key_N) { Assistant.newChat(); root.history = false; root.focusInput(); event.accepted = true; }
        else if (event.modifiers === Qt.ControlModifier && event.key === Qt.Key_H) { root.history = !root.history; event.accepted = true; }
        else if (event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown) {
            const step = list.height * 0.8 * (event.key === Qt.Key_PageUp ? -1 : 1);
            list.follow = false;
            list.contentY = Math.max(list.originY, Math.min(list.contentY + step, Math.max(list.originY, list.originY + list.contentHeight + list.bottomMargin - list.height)));
            event.accepted = true;
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Appearance.spacing.s
        spacing: Appearance.spacing.s

        SurfaceHeader {
            icon: root.agent?.icon ?? "smart_toy"
            title: root.history ? Translation.tr("Earlier chats") : Assistant.name
            subtitle: root.history ? "" : Assistant.stage || (Assistant.turn ? Translation.tr("Answering") : Assistant.title)
            HeaderIconButton { Keys.onBacktabPressed: root.step(true); icon: root.history ? "arrow_back" : "history"; tooltip: root.history ? Translation.tr("Back to the chat") : Translation.tr("Earlier chats (Ctrl+H)"); onClicked: root.history = !root.history }
            HeaderIconButton { icon: "edit_square"; tooltip: Translation.tr("New chat (Ctrl+N)"); enabled: !Assistant.turn; opacity: enabled ? 1 : 0.4; onClicked: { Assistant.newChat(); root.history = false; root.focusInput(); } }
            HeaderIconButton { icon: "close"; danger: true; tooltip: Translation.tr("Close (Esc)"); onClicked: GlobalStates.sidebarLeftOpen = false }
        }

        SettingsSegmented { // more than one agent
            visible: Assistant.agents.length > 1 && !root.history
            Layout.fillWidth: true
            enabled: !Assistant.turn
            options: Assistant.agents.map(a => ({ label: a.name, value: Assistant.idOf(a) }))
            currentValue: Assistant.idOf(Assistant.agent)
            onSelected: value => Assistant.selectAgent(value)
        }

        Repeater { // what the agent can use, on only when wanted
            model: root.history ? [] : root.agent?.services ?? []
            Card {
                id: serviceCard
                required property var modelData
                readonly property bool busy: Assistant.serviceBusy === modelData.id
                readonly property bool on: Assistant.serviceOn[modelData.id] ?? false
                Layout.fillWidth: true
                implicitHeight: 44
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Appearance.spacing.m
                    anchors.rightMargin: Appearance.spacing.m
                    spacing: Appearance.spacing.s
                    MaterialSymbol { text: serviceCard.modelData.icon ?? "extension"; iconSize: 20; color: serviceCard.on ? Appearance.colors.colPrimary : Appearance.colors.colSubtext }
                    StyledText { text: serviceCard.modelData.name; color: Appearance.colors.colOnLayer2; textFormat: Text.PlainText }
                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colSubtext
                        text: serviceCard.busy ? (serviceCard.on ? Translation.tr("Turning off") : Translation.tr("Turning on, this can take a minute")) : serviceCard.on ? Translation.tr("On") : Translation.tr("Off")
                    }
                    StyledSwitch {
                        id: serviceSwitch
                        checked: serviceCard.on
                        enabled: !Assistant.turn // not while it is switched either: a disabled switch loses the keyboard focus
                        Accessible.name: serviceCard.modelData.name
                        Keys.onReturnPressed: serviceSwitch.click()
                        Keys.onEnterPressed: serviceSwitch.click()
                        onClicked: {
                            Assistant.setService(serviceCard.modelData.id, !serviceCard.on, null);
                            serviceSwitch.checked = Qt.binding(() => serviceCard.on);
                        }
                    }
                }
            }
        }
        StyledText {
            visible: Assistant.serviceError.length > 0 && !root.history
            Layout.fillWidth: true
            Layout.leftMargin: Appearance.spacing.m
            text: Assistant.serviceError
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colError
        }

        Loader {
            active: root.history
            visible: active
            Layout.fillWidth: true
            Layout.fillHeight: true
            sourceComponent: AssistantHistory { onPicked: root.history = false; onTabbedOut: root.step(false) }
        }

        Item {
            visible: !root.history
            Layout.fillWidth: true
            Layout.fillHeight: true

            StyledListView {
                id: list
                property bool follow: true // stay at the newest line until the user scrolls up
                anchors.fill: parent
                clip: true
                spacing: Appearance.spacing.s
                popin: false
                add: null
                reuseItems: false
                cacheBuffer: 600
                bottomMargin: Appearance.spacing.s
                model: ScriptModel { values: Assistant.entries }
                delegate: AssistantEntry {}
                footer: Item { // what it is doing, where the answer will come: an empty panel looks broken
                    width: list.width
                    implicitHeight: wait.visible ? wait.implicitHeight + Appearance.spacing.s : 0
                    AssistantFold {
                        id: wait
                        visible: Assistant.turn && Assistant.stage !== ""
                        y: Appearance.spacing.s
                        width: parent.width
                        icon: "hourglass_empty"
                        label: Assistant.stage
                        busy: visible
                    }
                }
                onContentHeightChanged: if (follow) stick.restart()
                onHeightChanged: if (follow) stick.restart()
                onMovementEnded: follow = atYEnd
                onAtYEndChanged: if (atYEnd) follow = true
                WheelHandler { // before the list's own scrolling: scrolling up lets go of the end
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    blocking: false
                    onWheel: event => { if (event.angleDelta.y > 0) list.follow = false; }
                }
                Timer { id: stick; interval: 1; onTriggered: if (list.follow) list.toEnd() }
                // an answer comes in blocks: the text above glides up to make room; from further away it is simply there
                function toEnd() {
                    const end = () => originY + contentHeight + bottomMargin - height, way = end() - contentY;
                    if (Appearance.reduceMotion || way <= 1 || way > height / 2) {
                        glide.stop();
                        positionViewAtEnd(); // leaves the margin under the last line out
                        if (contentHeight + topMargin + bottomMargin > height) contentY = end();
                        return;
                    }
                    glide.to = end();
                    glide.restart();
                }
                onFollowChanged: if (!follow) glide.stop()
                onMovementStarted: glide.stop()
                Anim { id: glide; target: list; property: "contentY"; type: Anim.StandardSmall; baseDuration: 220; curve: Appearance.animationCurves.expressiveEffects }
                Connections { target: Assistant; function onAdded() { if (list.follow) stick.restart(); } }
            }

            HeaderIconButton { // back to the newest line
                visible: !list.atYEnd && !list.follow && list.contentHeight > list.height
                anchors { right: parent.right; bottom: parent.bottom; margins: Appearance.spacing.s }
                icon: "arrow_downward"
                tooltip: Translation.tr("Newest message")
                iconColor: Appearance.colors.colOnSecondaryContainer
                onClicked: { list.follow = true; list.toEnd(); }
                Rectangle { z: -1; anchors.fill: parent; radius: parent.radius; color: Appearance.colors.colSecondaryContainer }
            }

            ColumnLayout { // nothing asked yet
                visible: Assistant.entries.length === 0 && !Assistant.turn
                anchors.centerIn: parent
                width: Math.min(parent.width, 340)
                spacing: Appearance.spacing.s
                MaterialShapeWrappedMaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.agent?.icon ?? "smart_toy"
                    shape: MaterialShape.Shape.Cookie7Sided
                    padding: Appearance.spacing.m
                    iconSize: 40
                }
                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.bottomMargin: Appearance.spacing.s
                    font.pixelSize: Appearance.font.pixelSize.large
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer1
                    text: Translation.tr("Ask %1").arg(Assistant.name)
                }
                Repeater {
                    model: root.agent?.prompts ?? []
                    RippleButton {
                        id: quick
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: quickRow.implicitHeight + 2 * Appearance.spacing.s
                        buttonRadius: Appearance.rounding.verysmall
                        colBackground: Appearance.colors.colLayer2
                        colBackgroundHover: Appearance.colors.colLayer2Hover
                        rippleEnabled: false
                        activeFocusOnTab: true
                        enabled: !Assistant.serviceBusy
                        Accessible.name: modelData.text
                        Keys.onReturnPressed: quick.clicked()
                        Keys.onEnterPressed: quick.clicked()
                        onClicked: Assistant.askWith(modelData.service ?? "", modelData.text)
                        contentItem: RowLayout {
                            id: quickRow
                            spacing: Appearance.spacing.s
                            MaterialSymbol { Layout.leftMargin: Appearance.spacing.xs; text: quick.modelData.icon ?? "chat"; iconSize: 20; color: Appearance.colors.colSubtext }
                            StyledText { Layout.fillWidth: true; text: quick.modelData.text; textFormat: Text.PlainText; wrapMode: Text.Wrap; color: Appearance.colors.colOnLayer2 }
                        }
                        FocusFrame { shown: quick.activeFocus; radius: quick.buttonRadius }
                    }
                }
            }
        }

        Rectangle { // question field
            visible: !root.history
            Layout.fillWidth: true
            implicitHeight: Math.max(48, Math.min(input.implicitHeight, root.height * 0.4))
            radius: Appearance.rounding.card
            color: Appearance.colors.colLayer2
            border.width: input.activeFocus ? 2 : 1
            border.color: input.activeFocus ? Appearance.colors.colPrimary : Appearance.colors.colHairline
            RowLayout {
                anchors.fill: parent
                spacing: 0
                ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: availableWidth
                    clip: true
                    StyledTextArea {
                        id: input
                        wrapMode: TextArea.Wrap
                        leftPadding: Appearance.spacing.m
                        topPadding: 14
                        bottomPadding: 14
                        background: null
                        color: Appearance.colors.colOnLayer2
                        placeholderTextColor: Appearance.colors.colSubtext
                        placeholderText: Translation.tr("Ask %1").arg(Assistant.name)
                        Accessible.name: placeholderText
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) { // the field would write a tab
                                root.step(event.key === Qt.Key_Backtab || !!(event.modifiers & Qt.ShiftModifier));
                                event.accepted = true;
                                return;
                            }
                            if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return;
                            event.accepted = true;
                            if (event.modifiers & Qt.ShiftModifier) input.insert(input.cursorPosition, "\n");
                            else root.send();
                        }
                    }
                }
                HeaderIconButton {
                    id: sendButton
                    Keys.onTabPressed: root.step(false)
                    Layout.alignment: Qt.AlignBottom
                    Layout.margins: 7
                    enabled: Assistant.turn ? !Assistant.stopping : input.text.trim().length > 0 && !Assistant.serviceBusy
                    opacity: enabled ? 1 : 0.4
                    icon: Assistant.turn ? "stop" : "arrow_upward"
                    fill: 1
                    iconColor: Appearance.colors.colPrimary
                    tooltip: Assistant.turn ? Translation.tr("Stop") : Translation.tr("Send (Enter)")
                    onClicked: Assistant.turn ? Assistant.stop() : root.send()
                }
            }
        }
    }

    component FocusFrame: Rectangle {
        property bool shown: false
        anchors.fill: parent
        color: "transparent"
        border.width: shown ? 2 : 1
        border.color: shown ? Appearance.colors.colPrimary : Appearance.colors.colHairline
    }
}
