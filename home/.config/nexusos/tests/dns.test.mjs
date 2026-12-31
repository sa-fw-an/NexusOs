// node dns.test.mjs [quickshell folder] : what is taken as DNS servers and search domains (nexus/services/network/dns.js)
import { load, eq, end } from "./lib.mjs"
const D = load("nexus/services/network/dns.js", "servers, domains, changes, takes")
for (const [t, want] of [["", { four: [], six: [] }], ["1.1.1.1, 8.8.8.8", { four: ["1.1.1.1", "8.8.8.8"], six: [] }], ["2606:4700::1111;9.9.9.9", { four: ["9.9.9.9"], six: ["2606:4700::1111"] }],
    ["1.1.1.1#one.one.one.one 2606:4700::1111#one.one.one.one", { four: ["1.1.1.1#one.one.one.one"], six: ["2606:4700::1111#one.one.one.one"] }], ["fe80::1%wlan0", null], ["1.1.1.1#", null], ["one#1.1.1.1", null], ["::1", { four: [], six: ["::1"] }], ["2001:db8:1:2:3:4:5:6", { four: [], six: ["2001:db8:1:2:3:4:5:6"] }],
    ["1.1.1", null], ["256.1.1.1", null], ["01.1.1.1", null], ["1.1.1.1/24", null], ["dns.google", null], ["1:2", null], ["1::2::3", null], [":::", null], ["1:2:3:4:5:6:7:8:9", null], ["12345::1", null], ["-1.1.1.1", null], ["$(id)", null]])
    eq(`servers ${t}`, D.servers(t), want)
for (const [t, want] of [["", []], ["Example.com. lan", ["example.com", "lan"]], ["a_b.local", ["a_b.local"]], ["-x.com", null], ["a..b", null], ["~.", ["~."]], ["~", null], ["~corp.com", ["~corp.com"]], ["~~x", null], ["a b;$(id)", null], ["x".repeat(64), null]]) eq(`domains ${t}`, D.domains(t), want)
const BOTH = { four: true, six: true }
eq("back to those of the network", D.changes([], [], [], BOTH), ["ipv4.dns", "", "ipv4.ignore-auto-dns", "no", "ipv4.dns-search", "", "ipv6.dns", "", "ipv6.ignore-auto-dns", "no", "ipv6.dns-search", ""])
eq("only IPv4 typed: the IPv6 ones of the network step aside too", D.changes(["1.1.1.1"], [], ["lan"], BOTH).slice(6), ["ipv6.dns", "", "ipv6.ignore-auto-dns", "yes", "ipv6.dns-search", "lan"])
eq("IPv6 turned off: not a word about it", D.changes(["1.1.1.1"], [], ["lan"], { four: true, six: false }), ["ipv4.dns", "1.1.1.1", "ipv4.ignore-auto-dns", "yes", "ipv4.dns-search", "lan"])
eq("which take servers", ["auto", "manual", "dhcp", "disabled", "ignore", "link-local", "shared", ""].map(D.takes), [true, true, true, false, false, false, false, false])
end()
