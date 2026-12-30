import qs.services
import qs.services.assistant
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import QtQuick
import QtQuick.Layouts

// Earlier chats, as the agent keeps them; newest first.
ColumnLayout {
    id: root
    signal picked()
    signal tabbedOut() // Tab on the last chat
    property string query: ""
    readonly property var found: Assistant.chats.filter(c => (c.title ?? "").toLowerCase().includes(root.query.toLowerCase()))
    spacing: Appearance.spacing.s
    Component.onCompleted: { Assistant.listChats(); search.forceActiveFocus(); }

    function when(iso) {
        const d = new Date(iso);
        if (isNaN(d.getTime())) return "";
        const today = new Date().toDateString() === d.toDateString();
        return Qt.locale().toString(d, today ? Config.options.time.format : Config.options.time.shortDateFormat);
    }

    SearchField { id: search; Layout.fillWidth: true; placeholderText: Translation.tr("Search chats"); onTextChanged: root.query = text }
    StyledListView {
        id: list
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: Appearance.spacing.xxs
        popin: false
        model: root.found
        delegate: RippleButton {
            id: chat
            required property var modelData
            required property int index
            width: list.width
            implicitHeight: 44
            buttonRadius: Appearance.rounding.verysmall
            rippleEnabled: false
            activeFocusOnTab: true
            toggled: modelData.sessionId === Assistant.sessionId
            colBackgroundToggled: Appearance.colors.colCurrent
            colBackgroundToggledHover: Appearance.colors.colCurrentHover
            colRippleToggled: Appearance.colors.colLayer1Active
            enabled: !Assistant.turn
            Accessible.name: modelData.title || Translation.tr("Chat without a title")
            onClicked: { if (!chat.toggled) Assistant.openChat(modelData); root.picked(); }
            Keys.onReturnPressed: chat.clicked()
            Keys.onEnterPressed: chat.clicked()
            Keys.onTabPressed: event => { event.accepted = chat.index === list.count - 1; if (event.accepted) root.tabbedOut(); }
            contentItem: RowLayout {
                spacing: Appearance.spacing.s
                StyledText {
                    Layout.fillWidth: true
                    Layout.leftMargin: Appearance.spacing.xs
                    text: chat.modelData.title || Translation.tr("Chat without a title")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.weight: chat.toggled ? Font.Medium : Font.Normal
                    color: chat.toggled ? Appearance.colors.colOnCurrent : Appearance.colors.colOnLayer2
                }
                StyledText {
                    Layout.rightMargin: Appearance.spacing.xs
                    text: root.when(chat.modelData.updatedAt)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: chat.toggled ? Appearance.colors.colOnCurrent : Appearance.colors.colSubtext
                }
            }
        }
        StyledText {
            anchors.centerIn: parent
            visible: list.count === 0
            color: Appearance.colors.colSubtext
            text: Assistant.chatsLoading ? Translation.tr("Reading the chats") : root.query ? Translation.tr("No chat matches") : Translation.tr("No earlier chats")
        }
    }
}
