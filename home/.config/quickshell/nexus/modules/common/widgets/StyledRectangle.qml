import QtQuick
import qs.modules.common as C

// One place for the look of rectangles by the layer they are on.
Rectangle {
    enum ContentLayer { Background, Pane, Group, Subgroup, Control }
    property var contentLayer: StyledRectangle.ContentLayer.Pane // for effects such as shadows

    color: switch(contentLayer) {
        case StyledRectangle.ContentLayer.Background: return C.Appearance.colors.colLayer0;
        case StyledRectangle.ContentLayer.Pane: return C.Appearance.colors.colLayer1;
        case StyledRectangle.ContentLayer.Group: return C.Appearance.colors.colLayer2;
        case StyledRectangle.ContentLayer.Subgroup: return C.Appearance.colors.colLayer3;
        case StyledRectangle.ContentLayer.Control: return C.Appearance.colors.colLayer4;
        default: return C.Appearance.colors.colLayer1; // each case returns (no fall-through)
    }
}
