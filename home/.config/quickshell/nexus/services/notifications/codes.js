.pragma library
// The login code in a message ("Your OTP is 482913"), for the button "Copy code".
// After Omarchy's shell/plugins/notifications/Detect.js (MIT, basecamp/omarchy). A wrong button is worse than none.

const WORDS = /\b(?:code|otp|one[\s-]?time|verification|verify|passcode|pin|2fa|two[\s-]factor)\b|c[óo]digo|codice|kod|код|验证码|驗證碼|認証|인증/gi;
// "error code 4041", "ZIP code 90210", "Claude Code 2048"
const OTHER = /(?:error|exit|status|return|response|zip|postal|area|country|source|qr|bar|vs|claude)[\s-]*$/i;
const DIGITS = /(^|[^\w.,\/=-])((?:[A-Za-z]-)?(?:\d{3}[\s-]\d{3}|\d{4}[\s-]\d{4}|\d{4,8}))(?![\w-]|[.,:\/]\d|[\s-]\d)/g;
const MIXED = /(^|[^\w\/=-])([A-Z0-9]{5,8})(?![\w-])/g;
// an amount, part of a phone number, or the end of a card or account number
const NOT_BEFORE = /(?:rs\.?|inr|usd|eur|[₹$€£#]|ending(?: in| with)?|card|account|a\/c|order|invoice|no\.?|call|\d)[\s-]*$/i;

function all(re, text) {
    const found = [];
    re.lastIndex = 0;
    for (let m; (m = re.exec(text)) !== null;) found.push(m);
    return found;
}

function code(title, body) {
    const text = `${title ?? ""}\n${body ?? ""}`.slice(0, 2000), near = [];
    for (const m of all(WORDS, text)) if (!OTHER.test(text.slice(Math.max(0, m.index - 12), m.index))) near.push([m.index - 30, m.index + m[0].length + 72]);
    if (near.length === 0) return "";
    const find = (re, good) => {
        for (const m of all(re, text)) {
            const at = m.index + m[1].length;
            if (near.some(n => at >= n[0] && at < n[1]) && !NOT_BEFORE.test(text.slice(Math.max(0, at - 14), at)) && good(m[2])) return m[2];
        }
        return "";
    };
    return find(DIGITS, s => !/^(19\d\d|20[0-3]\d)$/.test(s)).replace(/^[A-Za-z]-/, "").replace(/[\s-]/g, "") || find(MIXED, s => /\d/.test(s) && /[A-Z]/.test(s));
}
