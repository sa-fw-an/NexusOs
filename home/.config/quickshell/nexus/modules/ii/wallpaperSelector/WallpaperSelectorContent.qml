import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.common.effects
import Quickshell

MouseArea {
    id: root
    property int columns: 4
    property real previewCellAspectRatio: 4 / 3
    property bool useDarkMode: Appearance.m3colors.darkmode
    readonly property bool online: GlobalStates.wallpaperSelectorOnline // the online collection instead of a folder
    readonly property var view: online ? collection.item : grid

    // the size ThumbnailImage asks for: in the screen's own pixels, and known only once the grid has its width
    readonly property string thumbnailSize: {
        const margin = (Appearance.sizes.wallpaperSelectorItemMargins + Appearance.sizes.wallpaperSelectorItemPadding) * 2;
        const dpr = (QsWindow.window as QsWindow)?.devicePixelRatio ?? 1;
        return grid.cellWidth <= margin ? "" : Images.thumbnailSizeNameForDimensions((grid.cellWidth - margin) * dpr, (grid.cellHeight - margin) * dpr);
    }
    onThumbnailSizeChanged: root.updateThumbnails()
    function updateThumbnails() {
        if (root.thumbnailSize !== "") Wallpapers.generateThumbnail(root.thumbnailSize);
    }

    Connections {
        target: Wallpapers
        function onDirectoryChanged() {
            grid.currentIndex = 0;
            root.updateThumbnails();
        }
    }

    // the empty field and both lists belong together: by now the field writes to the other list, and the service outlives this window
    function clearSearch() {
        filterField.text = "";
        Wallpapers.searchQuery = "";
        WallpaperCollection.query = "";
    }
    onOnlineChanged: root.clearSearch()
    Component.onCompleted: root.clearSearch()
    Component.onDestruction: Wallpapers.searchQuery = ""

    function handleFilePasting(event) {
        // the clipboard itself: the history cuts a long path, and puts several files on one line
        const first = Quickshell.clipboardText.split(/\r?\n/)[0].trim();
        if (/^(file:\/\/)?\//.test(first)) {
            let path = FileUtils.trimFileProtocol(first);
            if (first !== path) try { path = decodeURIComponent(path); } catch (e) {} // a "%" that is part of the name
            GlobalStates.wallpaperSelectorOnline = false;
            Wallpapers.setDirectory(path, true);
            event.accepted = true;
        } else {
            event.accepted = false; // No image, let text pasting proceed
        }
    }

    function selectWallpaperPath(filePath) {
        if (filePath && filePath.length > 0) {
            Wallpapers.select(filePath, root.useDarkMode);
            filterField.text = "";
        }
    }

    acceptedButtons: Qt.BackButton | Qt.ForwardButton
    onPressed: event => {
        if (event.button === Qt.BackButton) {
            root.goBack();
        } else if (event.button === Qt.ForwardButton && !root.online) {
            Wallpapers.navigateForward();
        }
    }
    function goBack() { // from the collection to the folder that was open, not one further in a folder nobody sees
        if (root.online) GlobalStates.wallpaperSelectorOnline = false;
        else Wallpapers.navigateBack();
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            GlobalStates.wallpaperSelectorOpen = false;
            event.accepted = true;
        } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_V) { // Intercept Ctrl+V to handle "paste to go to" in pickers
            root.handleFilePasting(event);
        } else if (event.modifiers & Qt.AltModifier && event.key === Qt.Key_Up) {
            if (!root.online) Wallpapers.navigateUp();
            event.accepted = true;
        } else if (event.modifiers & Qt.AltModifier && event.key === Qt.Key_Left) {
            root.goBack();
            event.accepted = true;
        } else if (event.modifiers & Qt.AltModifier && event.key === Qt.Key_Right) {
            if (!root.online) Wallpapers.navigateForward();
            event.accepted = true;
        } else if (event.key === Qt.Key_Left) {
            root.view?.moveSelection(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right) {
            root.view?.moveSelection(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Up) {
            root.view?.moveSelection(-root.columns);
            event.accepted = true;
        } else if (event.key === Qt.Key_Down) {
            root.view?.moveSelection(root.columns);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.view?.activateCurrent();
            event.accepted = true;
        } else if (event.key === Qt.Key_Backspace) {
            if (filterField.text.length > 0) {
                filterField.text = filterField.text.substring(0, filterField.text.length - 1);
            }
            filterField.forceActiveFocus();
            event.accepted = true;
        } else if (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_L) {
            if (!root.online) addressBar.focusBreadcrumb();
            event.accepted = true;
        } else if (event.key === Qt.Key_Slash) {
            filterField.forceActiveFocus();
            event.accepted = true;
        } else if (/^[^\x00-\x1f\x7f]/.test(event.text) && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) { // Ctrl+F has a text too: an invisible sign
            filterField.text += event.text;
            filterField.cursorPosition = filterField.text.length;
            filterField.forceActiveFocus();
            event.accepted = true;
        } else {
            event.accepted = false;
        }
    }

    implicitHeight: mainLayout.implicitHeight
    implicitWidth: mainLayout.implicitWidth

    StyledRectangularShadow {
        target: wallpaperGridBackground
    }
    Rectangle {
        id: wallpaperGridBackground
        anchors {
            fill: parent
            margins: Appearance.sizes.elevationMargin
        }
        focus: true
        border.width: 1
        border.color: Appearance.colors.colLayer0Border
        color: Appearance.colors.colLayer0
        radius: Appearance.rounding.screenRounding - Appearance.sizes.hyprlandGapsOut + 1

        implicitWidth: gridColumnLayout.implicitWidth
        implicitHeight: gridColumnLayout.implicitHeight

        RowLayout {
            id: mainLayout
            anchors.fill: parent
            spacing: -4

            Rectangle {
                Layout.fillHeight: true
                Layout.margins: Appearance.spacing.xs
                implicitWidth: quickDirColumnLayout.implicitWidth
                implicitHeight: quickDirColumnLayout.implicitHeight
                color: Appearance.colors.colLayer1
                radius: wallpaperGridBackground.radius - Layout.margins

                ColumnLayout {
                    id: quickDirColumnLayout
                    anchors.fill: parent
                    spacing: 0

                    StyledText {
                        Layout.margins: Appearance.spacing.m
                        font {
                            pixelSize: Appearance.font.pixelSize.normal
                            weight: Font.Medium
                        }
                        text: Translation.tr("Pick a wallpaper")
                    }
                    ListView {
                        // Quick dirs
                        Layout.fillHeight: true
                        Layout.margins: Appearance.spacing.xs
                        implicitWidth: 140
                        clip: true
                        model: [
                            {
                                icon: "home",
                                name: "Home",
                                path: Directories.home
                            },
                            {
                                icon: "docs",
                                name: "Documents",
                                path: Directories.documents
                            },
                            {
                                icon: "download",
                                name: "Downloads",
                                path: Directories.downloads
                            },
                            {
                                icon: "image",
                                name: "Pictures",
                                path: Directories.pictures
                            },
                            {
                                icon: "movie",
                                name: "Videos",
                                path: Directories.videos
                            },
                            {
                                icon: "",
                                name: "---",
                                path: "INTENTIONALLY_INVALID_DIR"
                            },
                            {
                                icon: "wallpaper",
                                name: "Wallpapers",
                                path: `${Directories.pictures}/Wallpapers`
                            },
                            {
                                icon: "cloud_download",
                                name: Translation.tr("Get more"),
                                path: "",
                                online: true
                            }]
                        delegate: RippleButton {
                            id: quickDirButton
                            required property var modelData
                            anchors {
                                left: parent.left
                                right: parent.right
                            }
                            onClicked: {
                                GlobalStates.wallpaperSelectorOnline = quickDirButton.modelData.online ?? false;
                                if (!root.online) Wallpapers.setDirectory(quickDirButton.modelData.path, true);
                            }
                            enabled: modelData.icon.length > 0
                            toggled: root.online ? (modelData.online ?? false) : !modelData.online && Wallpapers.directory === Qt.resolvedUrl(modelData.path)
                            colBackgroundToggled: Appearance.colors.colCurrent
                            colBackgroundToggledHover: Appearance.colors.colCurrentHover
                            colRippleToggled: Appearance.colors.colSecondaryContainerActive
                            buttonRadius: Appearance.rounding.verysmall
                            implicitHeight: 38

                            contentItem: RowLayout {
                                MaterialSymbol {
                                    color: quickDirButton.toggled ? Appearance.colors.colCurrentIcon : Appearance.colors.colOnLayer1
                                    iconSize: Appearance.font.pixelSize.larger
                                    text: quickDirButton.modelData.icon
                                    fill: quickDirButton.toggled ? 1 : 0
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignLeft
                                    font.weight: quickDirButton.toggled ? Font.Medium : Font.Normal
                                    color: quickDirButton.toggled ? Appearance.colors.colOnCurrent : Appearance.colors.colOnLayer1
                                    text: quickDirButton.modelData.name
                                }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                id: gridColumnLayout
                Layout.fillWidth: true
                Layout.fillHeight: true

                RowLayout {
                    visible: root.online
                    Layout.margins: Appearance.spacing.xs
                    Layout.leftMargin: Appearance.spacing.m
                    Layout.preferredHeight: addressBar.implicitHeight
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        color: WallpaperCollection.error !== "" && WallpaperCollection.all.length > 0 ? Appearance.colors.colError : Appearance.colors.colOnLayer0
                        text: WallpaperCollection.fetching !== "" ? Translation.tr("Downloading…")
                            : WallpaperCollection.all.length === 0 ? Translation.tr("NexusOS wallpapers")
                            : WallpaperCollection.error === "exists" ? Translation.tr("Another picture with this name is already in the folder")
                            : WallpaperCollection.error !== "" ? Translation.tr("The download did not finish. Try again.")
                            : Translation.tr("%1 wallpapers. Choose one to download and use it.").arg(WallpaperCollection.all.length)
                    }
                    RippleButton {
                        buttonRadius: Appearance.rounding.full
                        implicitHeight: 34
                        implicitWidth: pageLabel.implicitWidth + 28
                        onClicked: {
                            Qt.openUrlExternally(WallpaperCollection.page);
                            GlobalStates.wallpaperSelectorOpen = false;
                        }
                        contentItem: StyledText {
                            id: pageLabel
                            horizontalAlignment: Text.AlignHCenter
                            text: Translation.tr("View on GitHub")
                        }
                    }
                }

                AddressBar {
                    id: addressBar
                    visible: !root.online
                    Layout.margins: Appearance.spacing.xs
                    Layout.fillWidth: true
                    Layout.fillHeight: false
                    directory: Wallpapers.effectiveDirectory
                    onNavigateToDirectory: path => {
                        Wallpapers.setDirectory(path.length == 0 ? "/" : path, true);
                    }
                    radius: wallpaperGridBackground.radius - Layout.margins
                }

                Item {
                    id: gridDisplayRegion
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    StyledIndeterminateProgressBar {
                        id: indeterminateProgressBar
                        visible: !root.online && Wallpapers.thumbnailGenerationRunning && value == 0
                        anchors {
                            bottom: parent.top
                            left: parent.left
                            right: parent.right
                            leftMargin: Appearance.spacing.xs
                            rightMargin: Appearance.spacing.xs
                        }
                    }

                    StyledProgressBar {
                        visible: !root.online && Wallpapers.thumbnailGenerationRunning && value > 0
                        value: Wallpapers.thumbnailGenerationProgress
                        anchors.fill: indeterminateProgressBar
                    }

                    Loader {
                        id: collection
                        anchors.fill: parent
                        active: root.online
                        sourceComponent: CollectionGrid {
                            columns: root.columns
                            cellRatio: root.previewCellAspectRatio
                            bottomMargin: extraOptions.implicitHeight
                            darkMode: root.useDarkMode
                        }
                    }

                    StyledText { // empty folder, or nothing with that name
                        anchors.centerIn: parent
                        readonly property bool none: !root.online && grid.count === 0
                        visible: none && !reading.running
                        Timer { id: reading; interval: 300; running: parent.none } // not while the folder is only being read
                        text: Wallpapers.searchQuery.trim() ? Translation.tr("No wallpaper with this name") : Translation.tr("No pictures here yet")
                        color: Appearance.colors.colSubtext
                    }

                    GridView {
                        id: grid
                        visible: !root.online && Wallpapers.folderModel.count > 0

                        readonly property int columns: root.columns
                        readonly property int rows: Math.max(1, Math.ceil(count / columns))
                        property int currentIndex: 0

                        anchors.fill: parent
                        cellWidth: width / root.columns
                        cellHeight: cellWidth / root.previewCellAspectRatio
                        interactive: true
                        clip: true
                        keyNavigationWraps: true
                        boundsBehavior: Flickable.StopAtBounds
                        bottomMargin: extraOptions.implicitHeight
                        ScrollBar.vertical: StyledScrollBar {}

                        function moveSelection(delta) {
                            currentIndex = Math.max(0, Math.min(grid.model.count - 1, currentIndex + delta));
                            positionViewAtIndex(currentIndex, GridView.Contain);
                        }

                        function activateCurrent() {
                            const filePath = grid.model.get(currentIndex, "filePath");
                            root.selectWallpaperPath(filePath);
                        }

                        model: Wallpapers.folderModel
                        onModelChanged: currentIndex = 0
                        delegate: WallpaperDirectoryItem {
                            required property var modelData
                            required property int index
                            fileModelData: modelData
                            width: grid.cellWidth
                            height: grid.cellHeight
                            colBackground: (index === grid?.currentIndex || containsMouse) ? Appearance.colors.colSelected : (fileModelData.filePath === Config.options.background.wallpaperPath) ? Appearance.colors.colSecondaryContainer : ColorUtils.transparentize(Appearance.colors.colPrimaryContainer)
                            colText: (index === grid.currentIndex || containsMouse) ? Appearance.colors.colOnSelected : (fileModelData.filePath === Config.options.background.wallpaperPath) ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer0

                            onEntered: {
                                grid.currentIndex = index;
                            }

                            onActivated: {
                                root.selectWallpaperPath(fileModelData.filePath);
                            }
                        }

                        layer.enabled: true
                        layer.effect: OpacityMask {
                            maskSource: Rectangle {
                                width: gridDisplayRegion.width
                                height: gridDisplayRegion.height
                                radius: wallpaperGridBackground.radius
                            }
                        }
                    }

                    Row {
                        id: extraOptions
                        anchors {
                            bottom: parent.bottom
                            horizontalCenter: parent.horizontalCenter
                            bottomMargin: Appearance.spacing.s
                        }
                        spacing: Appearance.spacing.s
                        Toolbar {

                            IconToolbarButton {
                                implicitWidth: height
                                onClicked: {
                                    Wallpapers.openFallbackPicker(root.useDarkMode);
                                    GlobalStates.wallpaperSelectorOpen = false;
                                }
                                altAction: () => {
                                    Wallpapers.openFallbackPicker(root.useDarkMode);
                                    GlobalStates.wallpaperSelectorOpen = false;
                                    Config.options.wallpaperSelector.useSystemFileDialog = true;
                                }
                                text: "open_in_new"
                                StyledToolTip {
                                    text: Translation.tr("Use the system file picker instead\nRight-click to make this the default behaviour")
                                }
                            }

                            IconToolbarButton {
                                implicitWidth: height
                                visible: !root.online
                                onClicked: {
                                    Wallpapers.randomFromCurrentFolder(root.useDarkMode);
                                }
                                text: "ifl"
                                StyledToolTip {
                                    text: Translation.tr("Pick random from this folder")
                                }
                            }

                            IconToolbarButton {
                                implicitWidth: height
                                onClicked: root.useDarkMode = !root.useDarkMode
                                text: root.useDarkMode ? "dark_mode" : "light_mode"
                                StyledToolTip {
                                    text: Translation.tr("Click to toggle light/dark mode\n(applied when wallpaper is chosen)")
                                }
                            }

                            ToolbarTextField {
                                id: filterField
                                placeholderText: focus ? Translation.tr("Search wallpapers") : Translation.tr("Hit \"/\" to search")

                                // Style
                                clip: true
                                font.pixelSize: Appearance.font.pixelSize.small

                                // Search
                                onTextChanged: {
                                    if (root.online) WallpaperCollection.query = text;
                                    else {
                                        Wallpapers.searchQuery = text;
                                        grid.currentIndex = 0; // Enter takes the first match
                                    }
                                }

                                Keys.onPressed: event => {
                                    if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_V) { // Intercept Ctrl+V to handle "paste to go to" in pickers
                                        root.handleFilePasting(event);
                                        return;
                                    } else if (text.length !== 0) {
                                        // No filtering, just navigate grid
                                        if (event.key === Qt.Key_Down) {
                                            root.view?.moveSelection(root.columns);
                                            event.accepted = true;
                                            return;
                                        }
                                        if (event.key === Qt.Key_Up) {
                                            root.view?.moveSelection(-root.columns);
                                            event.accepted = true;
                                            return;
                                        }
                                    }
                                    event.accepted = false;
                                }
                            }
                        }

                        ToolbarPairedFab {
                            iconText: "close"
                            onClicked: GlobalStates.wallpaperSelectorOpen = false;
                            StyledToolTip {
                                text: Translation.tr("Cancel wallpaper selection")
                            }
                        }
                    }
                }
            }
        }
    }

    Connections {
        target: GlobalStates
        function onWallpaperSelectorOpenChanged() {
            if (GlobalStates.wallpaperSelectorOpen && monitorIsFocused) {
                filterField.forceActiveFocus();
            }
        }
    }

    Connections {
        target: Wallpapers
        function onChanged() {
            GlobalStates.wallpaperSelectorOpen = false;
        }
    }
}
