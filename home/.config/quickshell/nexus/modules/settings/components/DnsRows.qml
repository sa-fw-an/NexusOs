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
    property var had: ({ servers: "", search: "", on: { four: true, six: true } })
    spacing: 0
    onProfileChanged: root.read()
    Component.onCompleted: root.read()

    function read() {
        root.problem = "";
        if (root.profile !== "") reader.ask(["nmcli", "-e", "no", "-g", "ipv4.dns,ipv6.dns,ipv4.dns-search,ipv6.dns-search,ipv4.method,ipv6.method", "connection", "show", root.profile]);
    }
    function save() {
        const s = Dns.servers(servers.text), d = Dns.domains(search.text);
        const off = !s ? "" : s.four.length > 0 && !root.had.on.four ? "IPv4" : s.six.length > 0 && !root.had.on.six ? "IPv6" : "";
        root.problem = off ? Translation.tr("%1 is turned off for this network.").arg(off) : !s ? Translation.tr("A DNS server is an address such as 1.1.1.1.") : !d ? Translation.tr("A search domain is a name such as example.com.") : "";
        if (root.problem || (s.four.concat(s.six).join(", ") === root.had.servers && d.join(", ") === root.had.search)) return;
        // reapply changes the connection that is up without a break
        writer.ask(["sh", "-c", 'id=$1 dev=$2; shift 2; nmcli connection modify "$id" "$@" || exit; [ -z "$dev" ] || nmcli device reapply "$dev" || exit 99', "sh", root.profile, root.device].concat(Dns.changes(s.four, s.six, d, root.had.on)));
    }
    Request {
        id: reader
        onAnswered: text => {
            const [four, six, search4, search6, method4, method6] = text.split("\n").map(l => Dns.words(l).join(", ")), was = root.had;
            root.had = { servers: [four, six].filter(t => t).join(", "), search: search4 || search6 || "", on: { four: Dns.takes(method4), six: Dns.takes(method6) } };
            // what is being typed stays
            if (!servers.activeFocus || servers.text === was.servers) servers.text = root.had.servers;
            if (!search.activeFocus || search.text === was.search) search.text = root.had.search;
        }
    }
    Request {
        id: writer
        onAnswered: (text, code) => {
            root.read();
            if (code !== 0) root.problem = code === 99 ? Translation.tr("Saved. It holds from the next time you connect.") : Translation.tr("The change was not saved.");
        }
    }

    SettingsRow {
        title: Translation.tr("DNS servers")
        subtitle: root.problem || Translation.tr("Empty: those of the network.")
        SettingsTextField {
            id: servers
            implicitWidth: 200
            onEditingFinished: root.save()
        }
    }
    SettingsRow {
        title: Translation.tr("Search domains")
        subtitle: Translation.tr("“printer” then also finds “printer.example.com”.")
        SettingsTextField {
            id: search
            implicitWidth: 200
            onEditingFinished: root.save()
        }
    }
}
