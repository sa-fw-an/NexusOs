.pragma library
// What is typed as DNS servers and search domains, for nmcli. null: something in it is not one.

function words(text) { return (text ?? "").split(/[\s,;]+/).filter(w => w !== ""); }
function v4(s) { return /^(\d{1,3}\.){3}\d{1,3}$/.test(s) && s.split(".").every(n => Number(n) < 256 && String(Number(n)) === n); }
function v6(s) {
    if (!/^[0-9a-f:]+$/i.test(s) || (s.match(/::/g) ?? []).length > 1 || /:::/.test(s) || /^:[^:]|[^:]:$/.test(s)) return false;
    const parts = s.split(":").filter(p => p !== "");
    return parts.every(p => p.length <= 4) && (s.includes("::") ? parts.length < 8 : parts.length === 8);
}
function servers(text) {
    const all = words(text);
    return all.every(s => v4(s) || v6(s)) ? { four: all.filter(v4), six: all.filter(v6) } : null;
}
function domains(text) {
    const all = words(text).map(d => d.toLowerCase().replace(/\.$/, ""));
    return all.every(d => d.length < 254 && d.split(".").every(l => /^[a-z0-9_]([a-z0-9_-]{0,61}[a-z0-9])?$/.test(l))) ? all : null;
}
// the network's own servers only step aside when there are others
function changes(four, six, search) {
    return ["ipv4.dns", four.join(","), "ipv4.ignore-auto-dns", four.length + six.length > 0 ? "yes" : "no", "ipv6.dns", six.join(","), "ipv6.ignore-auto-dns", four.length + six.length > 0 ? "yes" : "no",
        "ipv4.dns-search", search.join(","), "ipv6.dns-search", search.join(",")];
}
