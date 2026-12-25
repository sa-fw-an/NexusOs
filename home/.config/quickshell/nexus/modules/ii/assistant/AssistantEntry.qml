import qs.services
import qs.services.assistant
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets.surface
import qs.modules.ii.sidebarLeft.aiChat
import QtQuick
import Quickshell

// One entry of the chat; `kind` picks how it looks.
Loader {
    id: root
    required property var modelData
    readonly property var entry: root.modelData
    width: ListView.view?.width ?? 0
    sourceComponent: ({ user: user, answer: answer, thought: thought, step: step, approval: approval, offer: offer, link: link })[root.entry?.kind] ?? notice

    Component {
        id: user
        Item {
            implicitHeight: box.height + Appearance.spacing.s
            Rectangle {
                id: box
                anchors.right: parent.right
                y: Appearance.spacing.s
                width: Math.min(question.implicitWidth, parent.width * 0.88)
                height: question.contentHeight + 2 * question.padding
                radius: Appearance.rounding.card
                color: Appearance.colors.colSecondaryContainer
                TextEdit {
                    id: question
                    width: parent.width
                    padding: Appearance.spacing.m
                    text: root.entry.text
                    textFormat: TextEdit.PlainText
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    renderType: Text.NativeRendering
                    font.family: Appearance.font.family.main
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnSecondaryContainer
                    selectedTextColor: Appearance.colors.colOnPrimary
                    selectionColor: Appearance.colors.colPrimary
                }
            }
        }
    }
    Component {
        id: answer
        Column {
            id: answerColumn
            readonly property var blocks: StringUtils.splitMarkdownBlocks(root.entry.text)
            spacing: Appearance.spacing.xs
            Repeater { // by number, so a growing answer changes its blocks instead of building them again
                model: answerColumn.blocks.length
                Loader {
                    id: block
                    required property int index
                    readonly property var part: answerColumn.blocks[block.index] ?? ({ type: "text", content: "" })
                    width: answerColumn.width
                    sourceComponent: block.part.type === "code" ? codeBlock : textBlock
                    Component { id: textBlock; AssistantText { markdown: block.part.content } }
                    Component {
                        id: codeBlock
                        MessageCodeBlock {
                            enableMouseSelection: true
                            segmentContent: String(block.part.content).replace(/\n+$/, "")
                            segmentLang: block.part.lang === "command" ? "bash" : block.part.lang
                            messageData: ({ thinking: false, functionPending: false })
                        }
                    }
                }
            }
            HeaderIconButton {
                id: copy
                visible: !root.entry.live
                implicitHeight: 28
                implicitWidth: 28
                iconSize: 16
                iconColor: Appearance.colors.colSubtext
                icon: copied.running ? "check" : "content_copy"
                tooltip: Translation.tr("Copy the answer")
                onClicked: { Quickshell.clipboardText = root.entry.text; copied.restart(); }
                Timer { id: copied; interval: 1500 }
            }
        }
    }
    Component {
        id: thought
        AssistantFold {
            icon: "neurology"
            label: root.entry.live ? Translation.tr("Thinking") : Translation.tr("Thoughts")
            detail: root.entry.text.trim()
            busy: root.entry.live
        }
    }
    Component {
        id: step
        AssistantFold {
            icon: root.entry.status === "failed" ? "error" : ({ read: "description", edit: "edit_document", delete: "delete", search: "search", execute: "terminal", fetch: "language", think: "neurology" })[root.entry.stepKind] ?? "build"
            iconColor: root.entry.status === "failed" ? Appearance.colors.colError : root.entry.status === "running" ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
            label: root.entry.status === "failed" ? Translation.tr("Not done: %1").arg(root.entry.text) : root.entry.text
            detail: root.entry.detail
            busy: root.entry.status === "running"
        }
    }
    Component { id: approval; AssistantApproval { entry: root.entry } }
    Component {
        id: offer
        AssistantNotice {
            readonly property var service: Assistant.service(root.entry.detail)
            icon: service?.icon ?? "power_settings_new"
            text: Translation.tr("%1 is off. This question may need it.").arg(service?.name ?? "")
            quote: root.entry.text
            SettingsButton { label: Translation.tr("Turn on and ask"); suggested: true; onClicked: Assistant.answerOffer(root.entry, true) }
            SettingsButton { label: Translation.tr("Ask without it"); onClicked: Assistant.answerOffer(root.entry, false) }
        }
    }
    Component {
        id: link
        Item {
            implicitHeight: openPage.implicitHeight
            SettingsButton { id: openPage; label: root.entry.text; onClicked: Assistant.openUrl(root.entry.url, root.entry.detail) }
        }
    }
    Component {
        id: notice
        AssistantNotice {
            icon: "info"
            text: root.entry.text
            quote: details.shown ? root.entry.detail : ""
            SettingsButton { id: details; property bool shown: false; visible: root.entry.detail !== ""; label: shown ? Translation.tr("Hide details") : Translation.tr("Details"); onClicked: shown = !shown }
            SettingsButton { visible: !!root.entry.action; label: root.entry.action?.label ?? ""; onClicked: Assistant.runAction(root.entry) }
        }
    }
}
