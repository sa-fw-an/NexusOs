import qs.services
import qs.services.assistant
import qs.modules.ii.assistant
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.common.effects

Item {
    id: root
    required property var scopeRoot
    property int sidebarPadding: 10
    anchors.fill: parent
    property bool aiChatEnabled: Config.options.policies.ai !== 0
    property bool translatorEnabled: Config.options.sidebar.translator.enable
    property var tabButtonList: [
        ...(Assistant.available ? [{"icon": Assistant.agent?.icon ?? "smart_toy", "name": Assistant.name}] : []),
        ...(root.aiChatEnabled ? [{"icon": "neurology", "name": Translation.tr("Intelligence")}] : []),
        ...(root.translatorEnabled ? [{"icon": "translate", "name": Translation.tr("Translator")}] : [])
    ]

    // A page is made once: when the assistant came or a switch changed, all of them were made again and a text that was being written was lost
    property var pages: ({})
    function page(key: string, component: Component): Item { return pages[key] ?? (pages[key] = component.createObject(root)); }

    Keys.onPressed: (event) => {
        if (event.modifiers === Qt.ControlModifier) {
            if (event.key === Qt.Key_PageDown) {
                swipeView.incrementCurrentIndex()
                event.accepted = true;
            }
            else if (event.key === Qt.Key_PageUp) {
                swipeView.decrementCurrentIndex()
                event.accepted = true;
            }
        }
    }

    ColumnLayout {
        anchors {
            fill: parent
            margins: sidebarPadding
        }
        spacing: sidebarPadding

        Toolbar {
            radius: Appearance.rounding.card
            visible: tabButtonList.length > 1
            Layout.alignment: Qt.AlignHCenter
            enableShadow: false
            ToolbarTabBar {
                id: tabBar
                Layout.alignment: Qt.AlignHCenter
                tabButtonList: root.tabButtonList
                // synced imperatively both ways (two mutual bindings were a binding loop)
                Connections {
                    target: swipeView
                    function onCurrentIndexChanged() { if (tabBar.currentIndex !== swipeView.currentIndex) tabBar.setCurrentIndex(swipeView.currentIndex); }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitWidth: swipeView.implicitWidth
            implicitHeight: swipeView.implicitHeight
            radius: Appearance.rounding.normal
            color: Appearance.colors.colLayer1

            SwipeView { // Content pages
                id: swipeView
                anchors.fill: parent
                spacing: Appearance.spacing.s
                Connections {
                    target: tabBar
                    function onCurrentIndexChanged() { if (swipeView.currentIndex !== tabBar.currentIndex) swipeView.setCurrentIndex(tabBar.currentIndex); }
                }

                clip: true
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: swipeView.width
                        height: swipeView.height
                        radius: Appearance.rounding.small
                    }
                }

                contentChildren: [
                    ...(Assistant.available ? [root.page("assistant", assistant)] : []),
                    ...(root.aiChatEnabled ? [root.page("aiChat", aiChat)] : []),
                    ...(root.translatorEnabled ? [root.page("translator", translator)] : []),
                    ...((root.tabButtonList.length === 0) ? [root.page("placeholder", placeholder)] : []),
                ]
            }
        }

        Component {
            id: assistant
            AssistantPage {}
        }
        Component {
            id: aiChat
            AiChat {}
        }
        Component {
            id: translator
            Translator {}
        }
        Component {
            id: placeholder
            Item {
                StyledText {
                    anchors.centerIn: parent
                    text: Translation.tr("This sidebar is empty.")
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }
}