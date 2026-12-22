.pragma library
// Strict arithmetic evaluator (recursive descent). No eval/Function: only numbers,
// + - * / ^ %, parentheses and unary signs. Returns null when the input isn't pure arithmetic.

// typed the programmer way: 2**3 -> 2^3
function norm(s) { return s.replace(/\*\*/g, "^") }

function looksArithmetic(s) {
    s = norm(s)
    return /\d/.test(s) && /^[\d\s.,+\-*/^%()×÷]+$/.test(s) && /[+\-*/^%×÷]/.test(s.replace(/^\s*-/, ""))
}

function evaluate(src) {
    let s = norm(src).replace(/×/g, "*").replace(/÷/g, "/").replace(/,/g, "").replace(/\s+/g, "")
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
        let v = term()
        for (;;) {
            if (eat("+")) v += term()
            else if (eat("-")) v -= term()
            else return v
        }
    }
    try {
        const v = expr()
        if (i !== s.length || !isFinite(v)) return null
        return format(v)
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

// Things qalc is good at: functions, constants, unit/base conversions.
function looksQalc(s) {
    if (/^\s*now\s+(to|in)\s+\S/i.test(s)) return true                                          // now to UTC+9
    if (/^\s*[$€£¥৳]\s*[\d.,]+\s+(to|in)\s+[a-zA-Z$€£¥৳]+\s*$/.test(s)) return true           // $20 to eur
    if (!/\d|\bpi\b/.test(s)) return false
    if (/^\s*(sqrt|cbrt|sin|cos|tan|asin|acos|atan|log|ln|log10|log2|abs|exp|round|floor|ceil|factorial)\s*\(/i.test(s)) return true
    if (/^\s*[\d.,]+\s*[a-zA-Z°$€£]+[23]?\s+(to|in)\s+[a-zA-Z°$€£]+[23]?\s*$/.test(s)) return true      // 5 km to mi
    if (/^\s*[\d.,]+\s*%\s+of\s+[\d.,]+\s*$/i.test(s)) return true
    if (/^\s*\d+\s*!\s*$/.test(s) || /^\s*[\d.]+\s+mod\s+[\d.]+\s*$/i.test(s)) return true           // 10!, 7 mod 3                           // 15% of 80
    if (/^[\d\s.,+\-*/^%()×÷!]*(pi|e|sqrt|ln|log)[\d\s.,+\-*/^%()×÷!a-z]*$/i.test(s) && /[+\-*/^()]/.test(s)) return true
    return false
}
