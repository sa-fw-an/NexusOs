.pragma library
// Strict arithmetic evaluator (recursive descent). No eval/Function: only numbers,
// + - * / ^ %, parentheses and unary signs. Returns null when the input isn't pure arithmetic.

// typed the programmer way: 2**3 -> 2^3; the minus sign of web pages and of our own results counts as "-"
function norm(s) { return s.replace(/\*\*/g, "^").replace(/−/g, "-") }

// One number as people write it, with the comma as thousands or decimal sign: 1,234 and 1,234.5 are English
// thousands, 7,5 and 1.234,56 are decimals. null = neither reading fits ("1,2,3"), so no answer instead of a wrong one.
// A language that writes 7,5 reads 1,234 as a decimal and 1.234 as thousands (decimalComma).
function plainNumber(t, decimalComma) {
    if (decimalComma && /^[1-9]\d{0,2}(\.\d{3})+$/.test(t)) return t.replace(/\./g, "")
    if (!t.includes(",")) return t
    if (decimalComma && /^\d*,\d+$/.test(t)) return t.replace(",", ".")
    if (/^0+,\d+$/.test(t)) return t.replace(",", ".") // 0,125: no thousands begin with a zero
    if (/^\d{1,3}(,\d{2,3})*,\d{3}(\.\d*)?$/.test(t)) return t.replace(/,/g, "") // also 1,00,000
    if (/^\d*,\d+$/.test(t)) return t.replace(",", ".")
    if (/^\d{1,3}(\.\d{3})+,\d+$/.test(t)) return t.replace(/\./g, "").replace(",", ".")
    return null
}

function looksArithmetic(s) {
    s = norm(s)
    if (/^(?:\d{4}([-/])(?:0?[1-9]|1[0-2])\1(?:0?[1-9]|[12]\d|3[01])|(?:0?[1-9]|[12]\d|3[01])([-/])(?:0?[1-9]|[12]\d|3[01])\2\d{4})$/.test(s.trim())) return false // a date
    return /\d/.test(s) && /^[\d\s.,+\-*/^%()×÷]+$/.test(s) && /[+\-*/^%×÷]/.test(s.replace(/^\s*-/, ""))
}

// The sum with every number read as above ("12*7,5" -> "12*7.5"); null = a number that cannot be read.
// "5 000" is one number, "10 20+5" and the phone number "+49 30 1234567" are none.
function read(src, decimalComma) {
    let clear = true
    const s = norm(src).replace(/\d[\d.,\s]*\d/g, t => { if (/\s/.test(t) && !/^\d{1,3}(\s\d{3})+([.,]\d+)?$/.test(t)) clear = false; return t.replace(/\s/g, "") }).replace(/[\d.,]*[.,][\d.,]*/g, t => { const n = plainNumber(t, decimalComma); if (n === null) clear = false; return n ?? t })
    return clear ? s : null
}

function evaluate(src, decimalComma) {
    let s = read(src, decimalComma)
    if (s === null) return null
    // "2(3+4)" and "(1+2)(3+4)" are products; ")30" is not one: "+49(0)30-123" is a phone number
    s = s.replace(/×/g, "*").replace(/÷/g, "/").replace(/([\d)])\(/g, "$1*(").replace(/\s+/g, "")
    // "(2+3" -> 5: close what is still open (macOS Spotlight / Calculator do the same)
    const open = (s.match(/\(/g) ?? []).length - (s.match(/\)/g) ?? []).length
    if (open > 0) s += ")".repeat(open)
    let i = 0
    function peek() { return s[i] }
    function eat(c) { if (s[i] === c) { i++; return true } return false }
    function number() {
        const m = /^(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?/.exec(s.slice(i))
        if (!m) throw "num"
        i += m[0].length
        return parseFloat(m[0])
    }
    function primary() {
        if (eat("(")) { const v = expr(); if (!eat(")")) throw "paren"; return v }
        return number()
    }
    function postfix() {
        let v = primary()
        while (peek() === "%") { i++; v = v / 100 }
        return v
    }
    function unary() {
        if (eat("-")) return -unary()
        if (eat("+")) return unary()
        return power()
    }
    function power() {
        const b = postfix()
        if (eat("^")) return Math.pow(b, unary())   // right-assoc
        return b
    }
    function term() {
        let v = unary()
        for (;;) {
            if (eat("*")) v *= unary()
            else if (eat("/")) v /= unary()
            else return v
        }
    }
    function expr() {
        const from = i
        let v = term(), share = percent(from)
        for (;;) {
            const c = peek()
            if (c !== "+" && c !== "-") return v
            const at = ++i, t = term(), by = !share && percent(at) ? v * t : t // 200 - 15% takes 15% of the 200, as on a calculator
            share = share && percent(at)
            v += c === "+" ? by : -by
        }
    }
    function percent(from) { return /^[\d.]+%$/.test(s.slice(from, i)) }
    try {
        const v = expr()
        if (i !== s.length || !isFinite(v)) return null
        return exactInt(s) ?? format(v)
    } catch (e) {
        return null
    }
}

// Whole numbers without rounding: 2^64 = 18446744073709551616. A number of this language is exact only up to 2^53 and QML's
// engine has no BigInt, so the digits are worked out as text. The same grammar with + - * ^ and parentheses;
// null = something else in it, or more than 40 digits on the way: then the rounded result counts.
function exactInt(s) {
    if (!/^[\d+\-*^()]+$/.test(s)) return null
    const LIMIT = 40
    let i = 0
    // a value is { neg, d }: d = the digits as text, without zeros in front
    function make(neg, d) {
        d = d.replace(/^0+(?=\d)/, "")
        if (d.length > LIMIT) throw "long"
        return { neg: neg && d !== "0", d: d }
    }
    function smaller(a, b) { return a.length !== b.length ? a.length < b.length : a < b }
    function plus(a, b) {
        let r = "", carry = 0
        for (let k = 1; k <= Math.max(a.length, b.length) || carry; k++) {
            const n = Number(a[a.length - k] ?? 0) + Number(b[b.length - k] ?? 0) + carry
            r = n % 10 + r; carry = n > 9 ? 1 : 0
        }
        return r
    }
    function minus(a, b) { // a >= b
        let r = "", borrow = 0
        for (let k = 1; k <= a.length; k++) {
            const n = Number(a[a.length - k]) - Number(b[b.length - k] ?? 0) - borrow
            borrow = n < 0 ? 1 : 0; r = n + 10 * borrow + r
        }
        return r
    }
    function add(a, b) {
        if (a.neg === b.neg) return make(a.neg, plus(a.d, b.d))
        return smaller(a.d, b.d) ? make(b.neg, minus(b.d, a.d)) : make(a.neg, minus(a.d, b.d))
    }
    function negate(a) { return make(!a.neg, a.d) }
    function times(a, b) {
        const r = new Array(a.d.length + b.d.length).fill(0)
        for (let x = a.d.length - 1; x >= 0; x--)
            for (let y = b.d.length - 1; y >= 0; y--) {
                const n = Number(a.d[x]) * Number(b.d[y]) + r[x + y + 1]
                r[x + y + 1] = n % 10; r[x + y] += Math.floor(n / 10)
            }
        return make(a.neg !== b.neg, r.join(""))
    }
    function raise(a, e) {
        if (e.neg) throw "fraction"
        const n = Number(e.d)
        if (a.d === "0" || a.d === "1") return n === 0 || !a.neg || Number(e.d[e.d.length - 1]) % 2 === 0 ? make(false, n === 0 ? "1" : a.d) : a
        let r = make(false, "1")
        for (let k = 0; k < n; k++) r = times(r, a) // stops by itself after 40 digits
        return r
    }
    function eat(c) { if (s[i] === c) { i++; return true } return false }
    function primary() {
        if (eat("(")) { const v = expr(); if (!eat(")")) throw "paren"; return v }
        const m = /^\d+/.exec(s.slice(i))
        if (!m) throw "num"
        i += m[0].length
        return make(false, m[0])
    }
    function unary() { if (eat("-")) return negate(unary()); if (eat("+")) return unary(); return power() }
    function power() { const b = primary(); return eat("^") ? raise(b, unary()) : b }
    function term() { let v = unary(); while (eat("*")) v = times(v, unary()); return v }
    function expr() {
        let v = term()
        for (;;) {
            if (eat("+")) v = add(v, term())
            else if (eat("-")) v = add(v, negate(term()))
            else return v
        }
    }
    try {
        const v = expr()
        return i === s.length ? (v.neg ? "-" : "") + v.d : null
    } catch (e) {
        return null
    }
}

function format(v) {
    if (Number.isSafeInteger(v)) return String(v)
    // past 1e15 show an exponent instead of a long run of made-up zeros
    if (Math.abs(v) >= 1e15) return Number(v.toPrecision(12)).toExponential().replace("e+", "e")
    let r = Number(v.toPrecision(12)).toString()
    return r
}

// "6.213711922 mi" -> "6.2137 mi" (macOS / Raycast show a short answer); trailing zeros go. Very small numbers keep four digits.
function short(v) {
    return (v ?? "").replace(/\d+([.,])\d{5,}/g, (m, sign) => {
        const n = Number(m.replace(",", "."))
        return (n > 0 && n < 0.001 ? String(Number(n.toPrecision(4))) : n.toFixed(4).replace(/\.?0+$/, "")).replace(".", sign)
    })
}

// qalc always runs with LC_ALL=C.UTF-8: in a language with a decimal comma it reads "7.5 km" as 75 km. Its answer, as the language writes it.
function local(v, decimalComma) { return decimalComma ? v.replace(/(\d)\.(?=\d)/g, "$1,") : v }

const MONEY = "$£¥৳฿\\u20a0-\\u20cf" // the last ones: € ₹ ₩ ₽ ₺ ₪ ...
const PURE = "[" + MONEY + "a-zA-Z°łčµμ]+[23²³]?(?:/[a-zA-Z]+[23²³]?)?" // a unit or a currency, also zł and Kč
const SIGNED = new RegExp("^\\s*[" + MONEY + "]\\s*[\\d.,]+\\s+(to|in)\\s+[" + MONEY + "a-zA-Złč]+\\s*$")
const PARTS = new RegExp("^(\\s*(?:-\\s*)?[" + MONEY + "]?\\s*[\\d.,]+\\s*[" + MONEY + "a-zA-Z°łčµμ]*(?:[23²³]?/[a-zA-Z]+[23²³]?)?)\\s+(in|to)\\s+([" + MONEY + "a-zA-Z°łčµμ][" + MONEY + "a-zA-Z°łčµμ ]*?(?:[23²³]?/[a-zA-Z]+[23²³]?)?)\\s*$", "i")
const CONVERT = new RegExp("^\\s*[−-]?\\s*[\\d.,]+\\s*" + PURE + "\\s+(to|in)\\s+" + PURE + "\\s*$")

// Things qalc is good at: functions, constants, unit/base conversions.
function looksQalc(s) {
    if (/^\s*now\s+(to|in)\s+\S/i.test(s)) return true                                          // now to UTC+9
    if (SIGNED.test(s)) return true           // $20 to eur
    if (!/\d|\bpi\b/.test(s)) return false
    if (/^\s*(sqrt|cbrt|sin|cos|tan|asin|acos|atan|log|ln|log10|log2|abs|exp|round|floor|ceil|factorial)\s*\(/i.test(s)) return true
    if (CONVERT.test(s)) return true      // 5 km to mi, -5 c to f, 100 km/h to mph
    if (/^\s*[\d.,]+\s*(%|per ?cent)\s+of\s+[\d.,]+\s*$/i.test(s)) return true           // 15% of 80
    if (/^\s*\d+\s*!\s*$/.test(s) || /^\s*[\d.]+\s+mod\s+[\d.]+\s*$/i.test(s)) return true           // 10!, 7 mod 3
    if (/^[\d\s.,+\-*/^%()×÷!]*(pi|e|sqrt|ln|log)[\d\s.,+\-*/^%()×÷!a-z]*$/i.test(s) && /[+\-*/^()]/.test(s)) return true
    return false
}

// log is the common logarithm, as on a calculator and in Excel; qalc's is the natural one, which people type as ln.
// With a base, log(8, 2), it stays qalc's.
function commonLog(s) {
    return s.replace(/\blog(?![a-z\d])/gi, (word, at) => {
        const rest = s.slice(at + word.length)
        if (!/^\s*\(/.test(rest)) return "log10"
        let depth = 0
        for (const c of rest) {
            if (c === "(") depth++
            else if (c === ")" && --depth === 0) break
            else if (c === "," && depth === 1) return word
        }
        return "log10"
    })
}

// What was typed, in the way qalc reads it
function qalcExpr(q, decimalComma) {
    // "1,000 usd": qalc reads a comma as the end of a list item; "1.500 g" is 1500 g where people write 7,5
    // log(8,2) and round(2.345,2) have two numbers, not 8.2: only 1,000 is one there
    const two = (t, at) => !decimalComma && t.includes(",") && !/^\d{1,3}(,\d{3})+(\.\d+)?$/.test(t) && /\b(?:log|round)\s*\([^(),]*$/i.test(q.slice(0, at))
    q = q.replace(/[\d.,]*\d[.,]\d[\d.,]*/g, (t, at) => two(t, at) ? t : plainNumber(t, decimalComma) ?? t).replace(/−/g, "-")
    q = commonLog(q)
    // "15% of 200" -> 30 (qalc reads "of" as a unit: "rem(15, 1 B)")
    q = q.replace(/^(\s*[\d.,]+\s*)(?:%|per ?cent)\s+of\s+/i, "$1% * ")
    const m = PARTS.exec(q)
    if (!m) return q
    // data sizes: qalc reads lower-case "kb" / "mb" as kilobarn / millibarn ("500 kb to mb" -> "500000000 mb")
    const T = { f: "°F", c: "°C", k: "K", fahrenheit: "°F", celsius: "°C", kelvin: "K", kmh: "km/h",
                kb: "kB", mb: "MB", gb: "GB", tb: "TB", pb: "PB", kib: "KiB", mib: "MiB", gib: "GiB", tib: "TiB", byte: "B", bytes: "B", "°f": "°F", "°c": "°C",
                // qalc knows these only in one way of writing and takes the others apart: "lbs" as pounds times seconds, "kw" as a thousand wavelengths, "pint" as pi times nt
                kg: "kg", kilo: "kg", kilos: "kg", km: "km", cm: "cm", "km/h": "km/h", lb: "lb", lbs: "lb", st: "stone", kw: "kW", kwh: "kWh", w: "W", v: "V", hz: "Hz", khz: "kHz", mhz: "MHz", ghz: "GHz",
                kj: "kJ", kcal: "kcal", btu: "Btu", ev: "eV", pa: "Pa", hpa: "hPa", kpa: "kPa", sec: "s", secs: "s", min: "min", mins: "min", hr: "h", hrs: "h",
                pint: "liquid_pint", pints: "liquid_pint", qt: "liquid_quart", quart: "liquid_quart", quarts: "liquid_quart" }
    // only when typed exactly like this: "mW", "MW", "mPa" and "MPa" are all units
    const SMALL = { mw: "mW", mv: "mV", mpa: "MPa", mj: "MJ", kn: "knot" }
    // in capitals: qalc reads KM as kelvin and KG as gauss
    const CAPS = { M: "m", KM: "km", CM: "cm", MM: "mm", MI: "mi", FT: "ft", IN: "in", YD: "yd", G: "g", KG: "kg", MG: "mg", LB: "lb", LBS: "lb", OZ: "oz", ML: "ml", CL: "cl", GAL: "gal",
                   TSP: "tsp", TBSP: "tbsp", KW: "kW", KWH: "kWh", HP: "hp", MPH: "mph", KMH: "km/h", "KM/H": "km/h", "M/S": "m/s", KN: "kN" }
    // a small b after a capital is a bit, as in Mb and Gb; mbps is megabits, too, but plain "mb" is meant as megabytes
    const data = u => /^[KMGT]b$/.test(u) ? u[0].replace("K", "k") + "bit" : T[u.toLowerCase()]
    const speed = u => { const m = /^([kmgt]b)(ps|\/s)$/i.exec(u); return !m ? undefined : (m[2] === "ps" && /b$/.test(m[1]) ? data(m[1][0].toUpperCase() + "b") : data(m[1])) + "/s" }
    const unit = u => CAPS[u] ?? SMALL[u] ?? speed(u) ?? data(u) ?? u
    const lhs = m[1].replace(/^(\s*(?:-\s*)?[\d.,]+)\s*([a-zA-Z°]+(?:\/[a-zA-Z]+)?)$/, (a, n, u) => unit(u) === u ? a : n + " " + unit(u))
    return lhs + " to " + unit(m[3])
}
