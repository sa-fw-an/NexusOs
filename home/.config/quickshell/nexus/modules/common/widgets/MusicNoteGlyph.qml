import qs.modules.common
import QtQuick

/**
 * NexusOS: the "nothing playing / no cover art" music-note glyph, shared by the Dashboard's
 * now-playing tile, the media island and the desktop Beat widget, so it looks the same everywhere.
 * A filled Material Symbol (fill 1), centred in its box; optionally on a sine-cookie disc.
 *
 *   MusicNoteGlyph { size: 76; color: Appearance.colors.colOnSecondaryContainer }                    // glyph only
 *   MusicNoteGlyph { size: 76; disc: true; discColor: Appearance.colors.colSecondaryContainer ... }  // on a cookie
 */
Item {
    id: root
    property real size: 76
    property color color: Appearance.colors.colOnSecondaryContainer
    property bool disc: false
    property color discColor: Appearance.colors.colSecondaryContainer
    property int sides: 12
    property real glyphScale: 0.4 // glyph size relative to the box (30 px in a 76 px disc)
    implicitWidth: root.size
    implicitHeight: root.size

    Loader {
        anchors.fill: parent
        active: root.disc
        sourceComponent: SineCookie {
            implicitSize: root.size
            sides: root.sides
            amplitude: 1.5
            color: root.discColor
        }
    }
    MaterialSymbol {
        anchors.centerIn: parent
        text: "music_note"
        fill: 1
        iconSize: Math.round(root.size * root.glyphScale)
        color: root.color
    }
}
