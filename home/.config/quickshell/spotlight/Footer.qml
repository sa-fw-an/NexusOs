pragma ComponentBehavior: Bound

import QtQuick

// footer: provider / selection on the left, primary action + Actions on the right
Item {
    id: footer
    required property var spot
    width: parent.width
    height: footer.spot.footerHeight
    Text {
        id: footGlyph
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        text: footer.spot.toast ? (footer.spot.toastBad ? "error" : "check_circle") : (footer.spot.modeInfo[footer.spot.mode]?.glyph ?? "search")
        font.family: Tokens.font.icon; font.pixelSize: Tokens.iconSize.small
        color: footer.spot.toast ? (footer.spot.toastBad ? footer.spot.cError : footer.spot.cAccent) : footer.spot.cDim
    }
    Text {
        anchors.left: footGlyph.right
        anchors.leftMargin: 8
        anchors.right: footHints.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: footer.spot.toast ? footer.spot.toast
            : footer.spot.mode === "emoji" ? (footer.spot.cur ? footer.spot.emoji.nameOf(footer.spot.cur) : "Emoji & symbols")
            : footer.spot.mode === "clip" ? "Clipboard history  ·  " + footer.spot.clips.length + (footer.spot.clips.length === 1 ? " entry" : " entries") + (footer.spot.clipPins.length ? ", " + footer.spot.clipPins.length + " pinned" : "") + (footer.spot.snippets.list.length ? ", " + footer.spot.snippets.list.length + (footer.spot.snippets.list.length === 1 ? " snippet" : " snippets") : "")
            : footer.spot.mode === "out" ? footer.spot.outTitle
            : footer.spot.mode ? footer.spot.modeInfo[footer.spot.mode].name
            : footer.spot.homeMode ? "Home  ·  cb clipboard  ·  w windows  ·  tr translate  ·  > commands"
            : "NexusOS Spotlight"
        font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
        color: footer.spot.toast ? (footer.spot.toastBad ? footer.spot.cError : footer.spot.cAccent) : footer.spot.cDim
    }
    Row {
        id: footHints
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        readonly property var acts: footer.spot.actionsFor(footer.spot.cur)
        // the markdown reader: scrolling is the main thing, Esc goes back
        HintChip {
            visible: footer.spot.mode === "out" && footer.spot.outMarkdown
            label: "Scroll"
            keys: "↑↓"
        }
        HintChip {
            visible: footer.spot.mode === "out" && footer.spot.outMarkdown
            label: "Back"
            keys: "Esc"
        }
        HintChip {
            visible: footHints.acts.length > 0 && !(footer.spot.mode === "out" && footer.spot.outMarkdown)
            label: footer.spot.confirmKey && footer.spot.confirmKey === footer.spot.cur?.key ? "Confirm" : (footHints.acts[0]?.label ?? "")
            keys: "↵"
            destructive: !!footer.spot.confirmKey && footer.spot.confirmKey === footer.spot.cur?.key
        }
        HintChip {
            visible: footHints.acts.length > 1
            label: "Actions"
            keys: "Ctrl K"
            strong: footer.spot.actionsOpen
        }
    }
}
