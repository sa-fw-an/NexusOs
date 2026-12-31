pragma Singleton
import Quickshell

Singleton {
    id: root

    /**
     * Formats a string according to the args that are passed in
     * @param { string } str
     * @param  {...any} args
     * @returns { string }
     */
    function format(str, ...args) {
        return str.replace(/{(\d+)}/g, (match, index) => typeof args[index] !== 'undefined' ? args[index] : match);
    }

    /**
     * Returns the domain of the passed in url or null
     * @param { string } url
     * @returns { string| null }
     */
    function getDomain(url) {
        const match = url.match(/^(?:https?:\/\/)?(?:www\.)?([^\/?#]+)/);
        return match ? match[1] : null;
    }

    /**
     * Returns the base url of the passed in url or null
     * @param { string } url
     * @returns { string | null }
     */

    /**
     * Escapes single quotes in shell commands
     * @param { string } str
     * @returns { string }
     */
    function shellSingleQuoteEscape(str) {
        return String(str)
        .replace(/'/g, "'\\''");
    }

    /**
     * Text that somebody has to judge before it is used: characters that are not drawn, or that turn the direction round, become a visible sign.
     */
    function visible(text) {
        return String(text ?? "").replace(/\uDB40[\uDC00-\uDFFF]|[\u0000-\u0008\u000B-\u001F\u007F-\u009F\u00AD\u034F\u061C\u115F\u1160\u17B4\u17B5\u180B-\u180F\u200B-\u200F\u2028-\u202E\u2060-\u206F\u3164\uFEFF\uFFA0\uFFF9-\uFFFB]/g, "\uFFFD");
    }

    /**
     * Markdown from somebody else, made safe to draw: a picture or raw HTML could load any address by itself, with private text in the link.
     * Pictures become links and tags become text; plain tags (b, br, ...), code and formulas drawn into the folder `drawn` stay.
     * Backticks count as code only when each line closes its own: otherwise Qt may see code elsewhere than we do.
     */
    function safeMarkdown(text, drawn = "") {
        const sure = !/\\`|<[a-z\/!?][^>]*`/i.test(text) && text.split("\n").every(line => {
            const runs = line.match(/`+/g) ?? [];
            return runs.length % 2 === 0 && runs.every((run, i) => i % 2 === 0 || run === runs[i - 1]);
        });
        return (sure ? text.split(/(`+[^`\n]*`+)/) : [text]).map((part, i) => i % 2 && !part.includes("|") ? part
            : part.replace(/!\[(?:latex\]\((\/[^()\s]*)\/[0-9a-f]{32}\.svg\))?/g, (all, folder) => folder && folder === drawn ? all : all.slice(1))
                .replace(/<(?!https?:\/\/[^\s<>`]*>)(?!\/?(?:br|b|i|u|s|em|strong|tt|code|pre|sub|sup)\s*\/?>)(?=[a-z\/!?])/gi, "&lt;")).join("");
    }

    /**
     * Splits markdown blocks into three different types: text, think, and code.
     * @param { string } markdown
     * @returns {Array<{type: "text" | "think" | "code", content: string, lang?: string, completed?: boolean}>}
     */
    function splitMarkdownBlocks(markdown) {
        // a fence has its own line, and only one of the same length ends it: code may hold ``` itself
        const regex = /^([ \t]*)(`{3,})[ \t]*(?:([^\s`]+)[^\n`]*)?\n([\s\S]*?)^[ \t]*\2`*[ \t]*$|<think>([\s\S]*?)<\/think>/gm;
        const language = word => (word ?? "").replace(/^[{.]+|[},]+$/g, ""); // "{r}", ".env"
        const atLeft = (code, indent) => indent ? code.replace(new RegExp(`^[ \\t]{1,${indent.length}}`, "gm"), "") : code; // code in a list
        markdown = markdown ?? "";
        /**
         * @type {{type: "text" | "think" | "code"; content: string; lang: string | undefined; completed: boolean | undefined}[]}
         */
        let result = [];
        let lastIndex = 0;
        let match;
        while ((match = regex.exec(markdown)) !== null) {
            if (match.index > lastIndex) {
                const text = markdown.slice(lastIndex, match.index);
                if (text.trim()) {
                    result.push({
                        type: "text",
                        content: text
                    });
                }
            }
            if (match[2]) {
                if (match[4] && match[4].trim()) {
                    result.push({
                        type: "code",
                        lang: language(match[3]),
                        content: atLeft(match[4], match[1]),
                        completed: true
                    });
                }
            } else if (match[0].startsWith('<think>')) {
                if (match[5] && match[5].trim()) {
                    result.push({
                        type: "think",
                        content: match[5],
                        completed: true
                    });
                }
            }
            lastIndex = regex.lastIndex;
        }
        // Handle any remaining text after the last match
        if (lastIndex < markdown.length) {
            const text = markdown.slice(lastIndex);
            // Check for unfinished <think> block
            const thinkStart = text.indexOf('<think>');
            const fence = text.match(/^([ \t]*)`{3,}[ \t]*(?:([^\s`]+)[^\n`]*)?(?:\n|$)/m);
            const codeStart = fence ? fence.index : -1;
            if (thinkStart !== -1 && (codeStart === -1 || thinkStart < codeStart)) {
                const beforeThink = text.slice(0, thinkStart);
                if (beforeThink.trim()) {
                    result.push({
                        type: "text",
                        content: beforeThink
                    });
                }
                const thinkContent = text.slice(thinkStart + 7);
                if (thinkContent.trim()) {
                    result.push({
                        type: "think",
                        content: thinkContent,
                        completed: false
                    });
                }
            } else if (codeStart !== -1) {
                const beforeCode = text.slice(0, codeStart);
                if (beforeCode.trim()) {
                    result.push({
                        type: "text",
                        content: beforeCode
                    });
                }
                const lang = language(fence[2]);
                const codeContent = atLeft(text.slice(codeStart + fence[0].length), fence[1]);
                if (codeContent.trim()) {
                    result.push({
                        type: "code",
                        lang,
                        content: codeContent,
                        completed: false
                    });
                }
            } else if (text.trim()) {
                result.push({
                    type: "text",
                    content: text
                });
            }
        }
        return result;
    }

    /**
     * Returns the original string with backslashes escaped
     * @param { string } str
     * @returns { string }
     */
    function escapeBackslashes(str) {
        return str.replace(/\\/g, '\\\\');
    }

    /**
     * Wraps words to supplied maximum length
     * @param { string | null } str
     * @param { number } maxLen
     * @returns { string }
     */

    /**
     * Line feeds and runs of spaces become one space: a line that is cut at its end still shows every line feed.
     * @param { string } str
     * @returns { string }
     */
    function oneLine(str) {
        return (str ?? "").replace(/\s+/g, " ").trim();
    }

    /**
     * Cleans up a music title by removing bracketed and special characters.
     * @param { string } title
     * @returns { string }
     */
    function cleanMusicTitle(title) {
        title = oneLine(title);
        const whole = title;
        // Brackets
        title = title.replace(/^ *\([^)]*\) */g, " "); // Round brackets
        title = title.replace(/^ *\[[^\]]*\] */g, " "); // Square brackets
        title = title.replace(/^ *\{[^\}]*\} */g, " "); // Curly brackets
        // Japanese brackets
        title = title.replace(/^ *【[^】]*】/, ""); // Touhou
        title = title.replace(/^ *《[^》]*》/, ""); // Album or series
        title = title.replace(/^ *「[^」]*」/, ""); // Opening and ending songs
        title = title.replace(/^ *『[^』]*』/, ""); // Opening and ending songs

        return title.trim() || whole.trim(); // "(Interlude)" is a title
    }

    /**
     * Converts seconds to a friendly time string (e.g. 1:23 or 1:02:03).
     * @param { number } seconds
     * @returns { string }
     */
    function friendlyTimeForSeconds(seconds) {
        if (!(seconds >= 0 && seconds < 1e9)) // a live stream says it is endless, or 292,000 years long
            return "0:00";
        seconds = Math.floor(seconds);
        const h = Math.floor(seconds / 3600);
        const m = Math.floor((seconds % 3600) / 60);
        const s = seconds % 60;
        if (h > 0) {
            return `${h}:${m.toString().padStart(2, '0')}:${s.toString().padStart(2, '0')}`;
        } else {
            return `${m}:${s.toString().padStart(2, '0')}`;
        }
    }

    /**
     * Escapes HTML special characters in a string.
     * @param { string } str
     * @returns { string }
     */

    /**
     * Cleans a cliphist entry by removing leading digits and tab.
     * @param { string } str
     * @returns { string }
     */
    function cleanCliphistEntry(str: string): string {
        return str.replace(/^\d+\t/, "");
    }

    /**
     * Checks if any substring in the list is contained in the string.
     * @param { string } str
     * @param { string[] } substrings
     * @returns { boolean }
     */
    function stringListContainsSubstring(str, substrings) {
        for (let i = 0; i < substrings.length; ++i) {
            if (str.includes(substrings[i])) {
                return true;
            }
        }
        return false;
    }

    /**
     * Removes the given prefix from the string if present.
     * @param { string } str
     * @param { string } prefix
     * @returns { string }
     */

    /**
     * Removes the first matching prefix from the string if present.
     * @param { string } str
     * @param { string[] } prefixes
     * @returns { string }
     */

}
