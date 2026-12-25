import QtQuick
import QtQuick.Controls as QC
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

// Settings > Users > Password: the password now, the new one, the new one again. ~/.local/bin/nexus-passwd does the
// change; the passwords go to it over stdin only, and the fields are emptied as soon as they are not needed.
SettingsDialog {
    id: root
    signal changed(string message)

    property string problem: ""
    property var problemField: null
    readonly property bool busy: proc.running
    title: Translation.tr("Change password")
    description: Translation.tr("At least 6 characters. Longer is better than complicated: three or four words you remember are good.")
    closePolicy: root.busy ? QC.Popup.NoAutoClose : QC.Popup.CloseOnEscape | QC.Popup.CloseOnPressOutside // not while the system is changing it

    function start() {
        root.forget();
        root.problem = "";
        root.problemField = null;
        root.open();
        oldField.forceActiveFocus(); // at once: what is typed while the window still moves belongs here
    }
    function forget() {
        for (const f of [oldField, newField, againField]) {
            f.clear();
            f.passwordVisible = false;
        }
        proc.secret = "";
    }
    function say(text, field) {
        root.problem = text;
        root.problemField = field;
        field?.forceActiveFocus();
        field?.selectAll();
    }
    function submit() {
        if (root.busy) return;
        if (oldField.text.length === 0) return root.say(Translation.tr("Enter the password you use now."), oldField);
        if (newField.text.length === 0) return root.say(Translation.tr("Enter a new password."), newField);
        if (Array.from(newField.text).length < 6) return root.say(Translation.tr("The new password is too short. Use at least 6 characters."), newField);
        if (newField.text === oldField.text) return root.say(Translation.tr("The new password is the same as the old one."), newField);
        if (againField.text !== newField.text) return root.say(againField.text.length === 0 ? Translation.tr("Enter the new password a second time.") : Translation.tr("The two new passwords are not the same."), againField);
        root.problem = "";
        root.problemField = null;
        proc.secret = `${oldField.text}\n${newField.text}\n`;
        proc.stdinEnabled = true;
        proc.answered = false;
        proc.running = true;
    }
    function answer(word) {
        if (proc.answered) return;
        proc.answered = true;
        proc.secret = "";
        switch (word) {
        case "ok":
        case "ok-keyring":
            root.close();
            root.changed(word === "ok" ? Translation.tr("Your password was changed. If a window ever asks for the password of your login keyring, it means the one you had before.")
                : Translation.tr("Your password was changed. The passwords saved by apps had another password before: you are asked for that one after the next login."));
            return;
        case "wrong": return root.say(Translation.tr("The current password is not right."), oldField);
        case "short": return root.say(Translation.tr("The new password is too short."), newField);
        case "simple": return root.say(Translation.tr("The new password is too easy to guess. Add a word or two."), newField);
        case "similar": return root.say(Translation.tr("The new password is too much like the old one or your name."), newField);
        case "same": return root.say(Translation.tr("The new password is the same as the old one."), newField);
        case "used": return root.say(Translation.tr("You have used this password before. Choose another one."), newField);
        case "busy": return root.say(Translation.tr("The system is changing accounts right now. Try again in a moment."), null);
        default: return root.say(Translation.tr("The password was not changed. The old one still works."), null);
        }
    }
    onOpened: if (oldField.text === "" && newField.text === "") oldField.forceActiveFocus()
    onClosed: root.forget()

    Process {
        id: proc
        property string secret: ""
        property bool answered: true
        command: [`${Quickshell.env("HOME")}/.local/bin/nexus-passwd`]
        stdout: StdioCollector { id: out }
        onStarted: {
            proc.write(proc.secret);
            proc.secret = "";
            proc.stdinEnabled = false;
        }
        onExited: root.answer(out.text.trim())
        onRunningChanged: if (!proc.running) Qt.callLater(() => root.answer("failed")) // the helper is missing: it never started
    }

    component Field: SettingsTextField {
        Layout.fillWidth: true
        password: true
        enabled: !root.busy
        maximumLength: 256
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        onTextEdited: if (root.problemField === this) { root.problem = ""; root.problemField = null; }
    }
    Field {
        id: oldField
        placeholderText: Translation.tr("Current password")
        onAccepted: newField.forceActiveFocus()
    }
    Field {
        id: newField
        placeholderText: Translation.tr("New password")
        onAccepted: againField.forceActiveFocus()
    }
    Field {
        id: againField
        placeholderText: Translation.tr("New password again")
        onAccepted: root.submit()
    }
    RowLayout {
        Layout.fillWidth: true
        visible: root.problem.length > 0
        spacing: Appearance.spacing.s
        MaterialSymbol {
            Layout.alignment: Qt.AlignTop
            text: "error"
            iconSize: 18
            color: Appearance.colors.colError
        }
        StyledText {
            Layout.fillWidth: true
            text: root.problem
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colError
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
        }
    }

    buttons: [
        Item { Layout.fillWidth: true },
        SettingsButton { label: Translation.tr("Cancel"); enabled: !root.busy; onClicked: root.close() },
        SettingsButton {
            label: root.busy ? Translation.tr("Changing…") : Translation.tr("Change password")
            suggested: true
            enabled: !root.busy
            onClicked: root.submit()
        }
    ]
}
