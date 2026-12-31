pragma ComponentBehavior: Bound

import QtQuick
import "preview"

// detail pane beside the list: clipboard entry, file preview, script output
Item {
    id: detail
    required property var spot
    readonly property alias document: mdFlick
    visible: opacity > 0
    opacity: detail.spot.detailMode && !detail.spot.emptyView ? 1 : 0
    Behavior on opacity { enabled: detail.spot.animateHeight; Anim { type: Anim.DefaultEffects } }
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    anchors.right: parent.right
    anchors.topMargin: 10
    anchors.bottomMargin: 10
    anchors.rightMargin: 12
    width: detail.spot.mode === "out" && detail.spot.outMarkdown ? parent.width - 24 : Math.round(parent.width * 0.42) - 20
    z: detail.spot.outMarkdown ? 5 : 0
    readonly property var it: detail.spot.cur
    readonly property string img: detail.spot.mode === "clip" && it?.kind === "clip" ? (it.pin !== undefined && it.image ? "file://" + it.image : (it.thumb ?? "")) : ""
    readonly property string txt: detail.spot.mode === "out" ? detail.spot.outText
        : it?.kind === "snip" || it?.kind === "snipsave" ? it.text
        : !it || it.kind !== "clip" ? ""
        : it.pin !== undefined ? (it.text ?? "")
        : it.isImage ? "" : (detail.spot.clipDetailId === it.id ? detail.spot.clipDetail : (it.preview ?? ""))

    Rectangle {      // SettingsGroup card
        anchors.fill: parent
        radius: Tokens.card.radius
        color: Tokens.card.color
        border.width: 1
        border.color: Tokens.card.border
    }
    // file preview (macOS Spotlight preview, DMS FileLauncherPreview): files mode only,
    // so the home list never changes width under the pointer
    Loader {
        anchors.fill: parent
        active: detail.spot.mode === "files" && detail.it?.kind === "file"
        sourceComponent: FilePreview {
            tk: Tokens
            textColor: detail.spot.cText
            dateTimeFormat: detail.spot.dateFmt ? detail.spot.dateFmt + "  " + (detail.spot.clock12 ? "h:mm AP" : "HH:mm") : ""
            path: detail.it?.path ?? ""
            isDir: !!detail.it?.dir
            iconSource: detail.it?.icon ?? ""
            onOpenRequested: { const a = detail.spot.actionsFor(detail.spot.cur); if (a.length) detail.spot.runAction(detail.spot.cur, a[0]) }
            onMenuRequested: detail.spot.openActions()
        }
    }
    Image {
        anchors.fill: parent
        anchors.margins: 10
        anchors.bottomMargin: 34
        visible: detail.img.length > 0
        source: detail.img
        sourceSize.width: 520
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        cache: false
    }
    // markdown document (script "@mode markdown"): rendered, scrollable (arrows / PgUp / PgDn / wheel)
    Rectangle {
        anchors.fill: parent
        radius: Tokens.card.radius
        visible: detail.spot.mode === "out" && detail.spot.outMarkdown
        color: Tokens.card.color
        border.width: 1
        border.color: Tokens.card.border
    }
    Flickable {
        id: mdFlick
        anchors.fill: parent
        anchors.margins: 16
        anchors.bottomMargin: 34
        visible: detail.spot.mode === "out" && detail.spot.outMarkdown
        clip: true
        contentWidth: width
        contentHeight: mdText.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        Behavior on contentY { Anim { type: Anim.StandardSmall } }
        Text {
            id: mdText
            width: mdFlick.width
            text: detail.spot.outMarkdown ? detail.spot.outText : ""
            textFormat: Text.MarkdownText
            wrapMode: Text.Wrap
            font.family: Tokens.font.main
            font.pixelSize: Tokens.pixelSize.smallie
            lineHeight: 1.2
            color: detail.spot.cText
            linkColor: detail.spot.cAccent
            onLinkActivated: link => Qt.openUrlExternally(link)
        }
    }
    Text {
        anchors.fill: parent
        anchors.margins: 12
        anchors.bottomMargin: 34
        visible: !detail.img && !(detail.spot.mode === "out" && detail.spot.outMarkdown)
        text: detail.txt
        wrapMode: Text.WrapAnywhere
        elide: Text.ElideRight
        textFormat: Text.PlainText
        font.family: Tokens.font.mono
        font.pixelSize: Tokens.pixelSize.smaller
        lineHeight: 1.15
        clip: true
        color: detail.spot.cText
    }
    Text {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 12
        text: detail.spot.mode === "out" && detail.spot.outMarkdown ? "PgUp / PgDn: page  ·  Enter: copy all"
            : detail.spot.mode === "out" ? detail.spot.outText.split("\n").length + " lines"
            : detail.img ? (detail.it?.pin !== undefined ? "Pinned image" : (detail.it?.title ?? ""))
        : detail.txt ? detail.txt.length + (detail.it?.kind === "clip" && detail.it.pin === undefined && detail.spot.clipDetailId === detail.it.id && detail.spot.clipDetailCut ? "+" : "") + " characters" + (detail.it?.pin !== undefined ? "  ·  pinned" : "") : ""
        elide: Text.ElideRight
        font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
        color: Tokens.colSubtext
    }
}
