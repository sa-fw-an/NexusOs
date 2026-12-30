pragma Singleton
import QtQuick
import Quickshell

// What a screen reader says for a control without a name of its own.
Singleton {
    id: root

    // The words drawn on `item`, in order. Icons are left out: their text is the name of a glyph ("content_copy").
    function words(item: var): string {
        if (!item) return "";
        if (item.iconSize !== undefined) return "";
        if (item.text !== undefined && item.font !== undefined) return String(item.text);
        const said = [];
        for (const child of item.children) {
            const part = child.visible || !item.visible ? root.words(child) : "";
            if (part !== "") said.push(part);
        }
        return said.join(", ");
    }

    // The title of the settings row that a field, list or switch lies in
    function row(item: var): string {
        for (let at = item?.parent; at; at = at.parent)
            if (at.isSettingsRow) return at.title;
        return "";
    }

    function join(a: string, b: string): string { return a !== "" && b !== "" && a !== b ? `${a}, ${b}` : a || b; }
}
