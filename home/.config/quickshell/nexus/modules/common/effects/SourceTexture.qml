import QtQuick

// The picture an effect reads: the input itself where it already is a texture of the right kind (a layer, a
// ShaderEffectSource, a stretched Image), else a copy. Same rules as Qt5Compat's SourceProxy (qgfxsourceproxy.cpp).
Item {
    id: root
    property var input: null
    property bool any: true      // any filtering will do
    property bool linear: true   // wanted filtering, when not `any`
    property rect sourceRect: Qt.rect(0, 0, 0, 0)

    readonly property bool isSource: root.input instanceof ShaderEffectSource
    readonly property Item layerOwner: {
        const i = root.input;
        if (!i) return null;
        if (i.layer.enabled) return i;
        return root.isSource && i.sourceItem?.layer.enabled ? i.sourceItem : null;
    }
    readonly property bool direct: {
        const i = root.input;
        if (!i) return true;
        if (root.layerOwner) return true;
        if (i.children.length > 0 || !(root.any || i.smooth === root.linear)) return false;
        const whole = root.sourceRect.width <= 0 || root.sourceRect.height <= 0;
        if (root.isSource) return whole || i.sourceRect === root.sourceRect;
        return root.sourceRect.x >= 0 && root.sourceRect.y >= 0 && i instanceof Image
            && i.fillMode === Image.Stretch && (i.sourceSize.width > 0 || i.sourceSize.height > 0);
    }
    readonly property Item output: root.direct ? (root.input ?? null) : copy.item

    Binding { target: root.layerOwner?.layer ?? null; property: "sourceRect"; value: root.sourceRect; when: root.layerOwner !== null; restoreMode: Binding.RestoreNone }
    Binding { target: root.layerOwner?.layer ?? null; property: "smooth"; value: root.any || root.linear; when: root.layerOwner !== null; restoreMode: Binding.RestoreNone }

    Loader {
        id: copy
        active: !root.direct
        sourceComponent: ShaderEffectSource {
            sourceItem: root.input
            sourceRect: root.sourceRect
            smooth: root.any || root.linear
        }
    }
}
