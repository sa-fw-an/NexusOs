import qs.modules.common
import qs.services.assistant
import QtQuick

// Text from an agent as Markdown. Pictures and raw HTML are not drawn: they could load any address by themselves.
TextEdit {
    id: root
    property string markdown: ""
    // headings are one or two steps smaller than on a page; code spans keep their characters, everything else loses "![" and "<tag"
    readonly property string safe: root.markdown.replace(/^(#{1,6})(?= )/gm, h => h.length < 3 ? "###" : "####").split(/(`+[^`]*`+)/).map((part, i) => i % 2 ? part
        : part.replace(/!\[/g, "[").replace(/<(?!https?:\/\/)(?=[a-zA-Z\/!?])/g, "&lt;")).join("")
    readOnly: true
    selectByMouse: true
    persistentSelection: false
    activeFocusOnPress: true
    textFormat: TextEdit.MarkdownText
    text: root.safe
    wrapMode: TextEdit.Wrap
    renderType: Text.NativeRendering
    color: Appearance.colors.colOnLayer2
    palette.link: Appearance.colors.colPrimary
    selectedTextColor: Appearance.colors.colOnSecondaryContainer
    selectionColor: Appearance.colors.colSecondaryContainer
    font.family: Appearance.font.family.reading
    font.pixelSize: Appearance.font.pixelSize.small
    font.hintingPreference: Font.PreferNoHinting
    onLinkActivated: link => Assistant.openUrl(link, "")
    HoverHandler { cursorShape: root.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor }
}
