import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.request
import "../../../services/network/dns.js" as Dns

// DNS servers and search domains of a saved network; empty: those the network gives
ColumnLayout {
    id: root
    property string profile: "" // its uuid
    property string device: ""
    property string problem: ""
    property var had: ({ servers: "", search: "" })
    spacing: 0
    onProfileChanged: root.read()
    Component.onCompleted: root.read()

    function read() {
        root.problem = "";
        if (root.profile !== "") reader.ask(["nmcli", "-e", "no", "-g", "ipv4.dns,ipv6.dns,ipv4.dns-search", "connection", "show", root.profile]);
    }
    function save() {
        const s = Dns.servers(servers.text), d = Dns.domains(search.text);
        root.problem = !s ? Translation.tr("A DNS server is an address such as 1.1.1.1.") : !d ? Translation.tr("A search domain is a name such as example.com.") : "";
        if (!s || !d || (s.four.concat(s.six).join(", ") === root.had.servers && d.join(", ") === root.had.search)) return;
        // reapply changes the connection that is up without a break
        writer.ask(["sh", "-c", 'id=$1 dev=$2; shift 2; nmcli connection modify "$id" "$@" && { [ -z "$dev" ] || nmcli device reapply "$dev"; }', "sh", root.profile, root.device].concat(Dns.changes(s.four, s.six, d)));
    }
    Request {
        id: reader
        onAnswered: text => {
            const [four, six, search] = text.split("\n").map(l => Dns.words(l).join(", "));
            root.had = { servers: [four, six].filter(t => t).join(", "), search: search ?? "" };
        }
    }
    Request {
        id: writer
        onAnswered: (text, code) => {
            root.read();
            if (code !== 0) root.problem = Translation.tr("The change was not saved.");
        }
    }

    SettingsRow {
        title: Translation.tr("DNS servers")
        subtitle: root.problem || Translation.tr("Empty: those of the network.")
        SettingsTextField {
            id: servers
            implicitWidth: 200
            text: root.had.servers
            onEditingFinished: root.save()
        }
    }
    SettingsRow {
        title: Translation.tr("Search domains")
        subtitle: Translation.tr("“printer” then also finds “printer.example.com”.")
        SettingsTextField {
            id: search
            implicitWidth: 200
            text: root.had.search
            onEditingFinished: root.save()
        }
    }
}
