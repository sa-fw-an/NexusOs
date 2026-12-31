.pragma library
// What is typed as DNS servers and search domains, for nmcli. null: something in it is not one.

function words(text) { return (text ?? "").split(/[\s,;]+/).filter(w => w !== ""); }
function v4(s) { return /^(\d{1,3}\.){3}\d{1,3}$/.test(s) && s.split(".").every(n => Number(n) < 256 && String(Number(n)) === n); }
function v6(s) {
    s = s.replace(/%[\w.-]+$/, ""); // fe80::1%wlan0
    if (!/^[0-9a-f:]+$/i.test(s) || (s.match(/::/g) ?? []).length > 1 || /:::/.test(s) || /^:[^:]|[^:]:$/.test(s)) return false;
    const parts = s.split(":").filter(p => p !== "");
    return parts.every(p => p.length <= 4) && (s.includes("::") ? parts.length < 8 : parts.length === 8);
}
function servers(text) {
    const all = words(text), bare = s => s.replace(/#[a-z0-9.-]+$/i, ""); // 1.1.1.1#one.one.one.one: encrypted, with the name to check
    return all.every(s => v4(bare(s)) || v6(bare(s))) ? { four: all.filter(s => v4(bare(s))), six: all.filter(s => v6(bare(s))) } : null;
}
function domains(text) {
    const all = words(text).map(d => d === "~." ? d : d.toLowerCase().replace(/\.$/, ""));
    return all.every(d => d === "~." || d.length < 254 && d.replace(/^~/, "").split(".").every(l => /^[a-z0-9_]([a-z0-9_-]{0,61}[a-z0-9])?$/.test(l))) ? all : null;
}
// NetworkManager takes none for a protocol that is turned off (disabled, ignore) or only works in the room (link-local, shared)
function takes(method) { return ["auto", "dhcp", "manual"].includes(method); }
// the network's own servers only step aside when there are others. `on`: the protocols that take some
function changes(four, six, search, on) {
    const own = four.length + six.length > 0 ? "yes" : "no", part = (ip, dns) => [ip + ".dns", dns.join(","), ip + ".ignore-auto-dns", own, ip + ".dns-search", search.join(",")];
    return [...(on.four ? part("ipv4", four) : []), ...(on.six ? part("ipv6", six) : [])];
}
