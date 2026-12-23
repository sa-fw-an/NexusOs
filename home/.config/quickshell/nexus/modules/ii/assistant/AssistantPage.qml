import qs
import qs.services
import qs.services.assistant
import qs.modules.common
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
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape && root.history) { root.history = false; event.accepted = true; }
        else if (event.modifiers === Qt.ControlModifier && event.key === Qt.Key_N) { Assistant.newChat(); root.history = false; event.accepted = true; }
        else if (event.modifiers === Qt.ControlModifier && event.key === Qt.Key_H) { root.history = !root.history; event.accepted = true; }
        else if (event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown) {
            const step = list.height * 0.8 * (event.key === Qt.Key_PageUp ? -1 : 1);
            list.follow = false;
            list.contentY = Math.max(list.originY, Math.min(list.contentY + step, Math.max(list.originY, list.originY + list.contentHeight - list.height)));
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
            HeaderIconButton { icon: root.history ? "arrow_back" : "history"; tooltip: root.history ? Translation.tr("Back to the chat") : Translation.tr("Earlier chats (Ctrl+H)"); onClicked: root.history = !root.history }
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
                        enabled: !Assistant.turn && !Assistant.serviceBusy
                        Accessible.name: serviceCard.modelData.name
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
            sourceComponent: AssistantHistory { onPicked: root.history = false }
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
                onContentHeightChanged: if (follow) stick.restart()
                onHeightChanged: if (follow) stick.restart()
                onMovementEnded: follow = atYEnd
                onAtYEndChanged: if (atYEnd) follow = true
                WheelHandler { // before the list's own scrolling: scrolling up lets go of the end
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    blocking: false
                    onWheel: event => { if (event.angleDelta.y > 0) list.follow = false; }
                }
                Timer { id: stick; interval: 1; onTriggered: if (list.follow) list.positionViewAtEnd() }
                Connections { target: Assistant; function onAdded() { if (list.follow) stick.restart(); } }
            }

            HeaderIconButton { // back to the newest line
                visible: !list.atYEnd && !list.follow && list.contentHeight > list.height
                anchors { right: parent.right; bottom: parent.bottom; margins: Appearance.spacing.s }
                icon: "arrow_downward"
                tooltip: Translation.tr("Newest message")
                iconColor: Appearance.colors.colOnSecondaryContainer
                onClicked: { list.follow = true; list.positionViewAtEnd(); }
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
                        KeyNavigation.priority: KeyNavigation.BeforeItem
                        KeyNavigation.tab: sendButton
                        Keys.onPressed: event => {
                            if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return;
                            event.accepted = true;
                            if (event.modifiers & Qt.ShiftModifier) input.insert(input.cursorPosition, "\n");
                            else root.send();
                        }
                    }
                }
                HeaderIconButton {
                    id: sendButton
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
