pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.services
import qs.services.core
import qs.modules.ii.captureBar.flow
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Scope {
    id: root

    function dismiss() {
        GlobalStates.regionSelectorOpen = false
    }

    property var action: RegionSelection.SnipAction.Copy
    property var selectionMode: RegionSelection.SelectionMode.RectCorners
    // the overlay opens on the screen you're on only (one frozen frame, not one per output)
    property string onScreen: ""
    // set by the capture toolbar only: where the picture goes ("folder" | "clipboard") and its timer
    property string saveTo: ""
    property int delay: 0
    property bool voice: false // a recording with the microphone
    function openHere(saveTo = "", delay = 0, voice = false) {
        if (GlobalStates.screenLocked) return;
        GlobalStates.regionSelectorOpen = false; // it may still show the border of an area being recorded
        root.saveTo = saveTo;
        root.delay = delay;
        root.voice = voice;
        root.onScreen = ActiveScreen.name;
        GlobalStates.regionSelectorOpen = true;
    }
    Connections {
        target: CaptureFlow
        function onAreaRequested(record, sound, saveTo, delay, voice) {
            root.action = !record ? RegionSelection.SnipAction.Copy
                : sound ? RegionSelection.SnipAction.RecordWithSound : RegionSelection.SnipAction.Record;
            root.selectionMode = RegionSelection.SelectionMode.RectCorners;
            root.openHere(saveTo, delay, voice);
        }
    }
    
    Variants {
        model: Screens.screens // no FALLBACK/zero-size screens (quickshell#919)
        delegate: Loader {
            id: regionSelectorLoader
            required property var modelData
            active: GlobalStates.regionSelectorOpen && (root.onScreen === "" || modelData.name === root.onScreen)

            sourceComponent: RegionSelection {
                screen: regionSelectorLoader.modelData
                onDismiss: root.dismiss()
                action: root.action
                selectionMode: root.selectionMode
                saveTo: root.saveTo
                delay: root.delay
                voice: root.voice
            }
        }
    }

    function screenshot() {
        root.action = RegionSelection.SnipAction.Copy
        root.selectionMode = RegionSelection.SelectionMode.RectCorners
        root.openHere()
    }

    function search() {
        root.action = RegionSelection.SnipAction.Search
        if (Config.options.search.imageSearch.useCircleSelection) {
            root.selectionMode = RegionSelection.SelectionMode.Circle
        } else {
            root.selectionMode = RegionSelection.SelectionMode.RectCorners
        }
        root.openHere()
    }

    function ocr() {
        root.action = RegionSelection.SnipAction.CharRecognition
        root.selectionMode = RegionSelection.SelectionMode.RectCorners
        root.openHere()
    }

    function record() {
        root.action = RegionSelection.SnipAction.Record
        root.selectionMode = RegionSelection.SelectionMode.RectCorners
        // If already open then re-trigger to stop recording
        if (GlobalStates.regionSelectorOpen) GlobalStates.regionSelectorOpen = false
        root.openHere()
    }

    function recordWithSound() {
        root.action = RegionSelection.SnipAction.RecordWithSound
        root.selectionMode = RegionSelection.SelectionMode.RectCorners
        // If already open then re-trigger to stop recording
        if (GlobalStates.regionSelectorOpen) GlobalStates.regionSelectorOpen = false
        root.openHere()
    }

    IpcHandler {
        target: "region"

        function screenshot() {
            root.screenshot()
        }
        function search() {
            root.search()
        }
        function ocr() {
            root.ocr()
        }
        function record() {
            root.record()
        }
        function recordWithSound() {
            root.recordWithSound()
        }
        // close the selector without taking anything (it takes keyboard focus OnDemand, so scripts need this)
        function close(): void {
            GlobalStates.regionSelectorOpen = false
        }
    }

    GlobalShortcut {
        name: "regionScreenshot"
        description: "Takes a screenshot of the selected region"
        onPressed: root.screenshot()
    }
    GlobalShortcut {
        name: "regionSearch"
        description: "Searches the selected region"
        onPressed: root.search()
    }
    GlobalShortcut {
        name: "regionOcr"
        description: "Recognizes text in the selected region"
        onPressed: root.ocr()
    }
    GlobalShortcut {
        name: "regionRecord"
        description: "Records the selected region"
        onPressed: root.record()
    }
    GlobalShortcut {
        name: "regionRecordWithSound"
        description: "Records the selected region with sound"
        onPressed: root.recordWithSound()
    }
}
