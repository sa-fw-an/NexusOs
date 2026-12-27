import QtQuick

// Text on the grid.
Text {
    color: Tui.fg
    font { family: Tui.font; pixelSize: Tui.size; letterSpacing: Tui.tracking }
    font.features: ({ calt: 0, liga: 0 }) // |> and << stay letters
    height: Tui.ch
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
    textFormat: Text.PlainText
}
