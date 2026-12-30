import QtQuick
import QtQuick.Layouts
import qs.modules.common.effects
import Quickshell
import Quickshell.Wayland
import qs.modules.common
import qs.services

Scope {
	id: root
	property bool failed;
	property string errorString;

	// Connect to the Quickshell global to listen for the reload signals.
	Connections {
		target: Quickshell

		function onReloadCompleted() {
			// no "Quickshell reloaded" toast on the user's screen for successful reloads
			// (only a failed reload still shows its error).
			root.failed = false;
			popupLoader.active = false;
			// also stop Quickshell's own grey "Config reloaded" toast
			Quickshell.inhibitReloadPopup();
		}

		function onReloadFailed(error: string) {
			// Close any existing popup before making a new one.
			popupLoader.active = false;
			Quickshell.inhibitReloadPopup(); // ours below replaces the built-in one

			root.failed = true;
			root.errorString = error;
			popupLoader.loading = true;
		}
	}

	// Keep the popup in a loader because it isn't needed most of the time
	LazyLoader {
		id: popupLoader

		PanelWindow {
			id: popup

			exclusiveZone: 0
			anchors.top: true
			margins.top: 0

			implicitWidth: rect.width + shadow.radius * 2
			implicitHeight: rect.height + shadow.radius * 2

			WlrLayershell.namespace: "quickshell:reloadPopup"

			// the type reference explains how the colors are blended.
			color: "transparent"

			Rectangle {
				id: rect
				anchors.centerIn: parent
				color: failed ? Appearance.colors.colErrorContainer : Appearance.colors.colLayer0 // tokens

				implicitHeight: layout.implicitHeight + 30
				implicitWidth: layout.implicitWidth + 30
				radius: Appearance.rounding.card
				border.width: 1
				border.color: Appearance.colors.colCardBorder

				// Fills the whole area of the rectangle, making any clicks go to it,
				// which dismiss the popup.
				MouseArea {
					id: mouseArea
					anchors.fill: parent
					onPressed: {
						popupLoader.active = false
					}

					// makes the mouse area track mouse hovering, so the hide animation
					// can be paused when hovering.
					hoverEnabled: true
				}

				ColumnLayout {
					id: layout
					spacing: 10
					anchors {
						top: parent.top
						topMargin: 10
						horizontalCenter: parent.horizontalCenter
					}

					Text {
						renderType: Text.NativeRendering
						font.family: Appearance.font.family.title
						font.pixelSize: Appearance.font.pixelSize.large
						font.weight: Font.Medium
						text: root.failed ? Translation.tr("Shell reload failed") : Translation.tr("Shell reloaded")
						color: failed ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnLayer0
					}

					Text {
						renderType: Text.NativeRendering
						font.family: Appearance.font.family.monospace
						font.pixelSize: Appearance.font.pixelSize.smallie
						text: root.errorString
						textFormat: Text.PlainText // it may quote code with < and >
						wrapMode: Text.Wrap
						Layout.maximumWidth: (popup.screen?.width ?? 1280) - 100
						color: failed ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnLayer0
						// When visible is false, it also takes up no space.
						visible: root.errorString != ""
					}
				}

				// A progress bar on the bottom of the screen, showing how long until the
				// popup is removed.
				Rectangle {
					z: 2
					id: bar
					color: failed ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnLayer0
					anchors.bottom: parent.bottom
					anchors.left: parent.left
					anchors.margins: 10
					height: 5
					radius: 9999

					PropertyAnimation {
						id: anim
						target: bar
						property: "width"
						from: rect.width - bar.anchors.margins * 2
						to: 0
						duration: failed ? 10000 : 1000
						onFinished: popupLoader.active = false

						// Pause the animation when the mouse is hovering over the popup,
						// so it stays onscreen while reading. This updates reactively
						// when the mouse moves on and off the popup.
						paused: mouseArea.containsMouse
					}
				}
				// Its bg
				Rectangle {
					z: 1
					id: bar_bg
					color: Qt.alpha(failed ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnLayer0, 0.18)
					anchors.bottom: parent.bottom
					anchors.left: parent.left
					anchors.margins: 10
					height: 5
					radius: 9999
					width: rect.width - bar.anchors.margins * 2
				}

				// We could set `running: true` inside the animation, but the width of the
				// rectangle might not be calculated yet, due to the layout.
				// In the `Component.onCompleted` event handler, all of the component's
				// properties and children have been initialized.
				Component.onCompleted: anim.start()
			}

			DropShadow {
				id: shadow
                anchors.fill: rect
                horizontalOffset: 0
                verticalOffset: 2
                radius: 6
                samples: radius * 2 + 1 // Ideally should be 2 * radius + 1, see qt docs
                color: Appearance.colors.colShadow
                source: rect
            }
		}
	}
}
