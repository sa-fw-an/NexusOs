// Which messages get "Copy code", and what it copies.
import { load, eq, end } from "./lib.mjs";
const C = load("nexus/services/notifications/codes.js", "code");
for (const [title, body, want] of [
    ["AX-HDFCBK", "482913 is your OTP for a payment of Rs 5000 at Amazon. Do not share it.", "482913"],
    ["AD-ICICIB", "OTP for INR 5000.00 on card ending 1234 is 739201. Valid for 10 minutes.", "739201"],
    ["Bank", "Your OTP for the payment of ₹12,500 to account 99881234 is 550173", "550173"],
    ["Google", "G-482913 is your Google verification code.", "482913"],
    ["WhatsApp", "Your WhatsApp code: 482-913", "482913"],
    ["Signal", "Your code is 482 913. Call 1800 123 4567 for help.", "482913"],
    ["Steam", "Your login code is A9F3K2", "A9F3K2"],
    ["Banco", "Tu código es 482913", "482913"], ["微信", "验证码 482913，请勿泄露", "482913"],
    ["Mail", "Use PIN 2048 to log in", "2048"],
    ["Verification code", "482913", "482913"],
    ["Bank", "Your code: 482913\nThank you", "482913"], ["Twice", "code 482913 or 550173", "482913"],
    ["GitHub", "412 tests passed", ""], ["Claude Code", "Finished build 20481", ""], ["Shop", "Order 482913 has been sent", ""],
    ["Backup", "Stopped with exit code 4041", ""], ["Mail", "Our ZIP code 90210 has changed", ""],
    ["Calendar", "Code review in 2026, room 12", ""], ["Bank", "Never tell anyone your OTP. Call 1800 123 4567.", ""],
    ["Bank", "Verify the payment of Rs. 5000 on card 4821", ""], ["News", "Please verify https://a.b/482913", ""],
    ["Chat", "the code is on the table", ""], ["", "", ""], [undefined, undefined, ""],
]) eq(`${title}: ${body}`, C.code(title, body), want);
end();
