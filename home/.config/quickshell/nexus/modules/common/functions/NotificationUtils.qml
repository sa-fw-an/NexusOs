pragma Singleton
import Quickshell
import qs.services

Singleton {
    id: root
    /**
     * @param { string } summary 
     * @returns { string }
     */
    function findSuitableMaterialSymbol(summary = "") {
        const defaultType = 'chat';
        if (summary.length === 0) return defaultType;

        const keywordsToTypes = {
            'your eyes': 'visibility',
            'to move': 'directions_walk',
            'for bed': 'bedtime',
            'reboot': 'restart_alt',
            'record': 'screen_record',
            'battery': 'power',
            'power': 'power',
            'screenshot': 'screenshot_monitor',
            'welcome': 'waving_hand',
            'time': 'schedule',
            'installed': 'download',
            'configuration reloaded': 'reset_wrench',
            'unable': 'question_mark',
            "couldn't": 'question_mark',
            'config': 'reset_wrench',
            'update': 'update',
            'ai response': 'neurology',
            'control': 'settings',
            'upsca': 'compare',
            'music': 'queue_music',
            'install': 'deployed_code_update',
            'input': 'keyboard_alt',
            'preedit': 'keyboard_alt',
            'startswith:file': 'folder_copy', // Declarative startsWith check
        };

        const lowerSummary = summary.toLowerCase();

        for (const [keyword, type] of Object.entries(keywordsToTypes)) {
            if (keyword.startsWith('startswith:')) {
                const startsWithKeyword = keyword.replace('startswith:', '');
                if (lowerSummary.startsWith(startsWithKeyword)) {
                    return type;
                }
            } else if (lowerSummary.includes(keyword)) {
                return type;
            }
        }

        return defaultType;
    }

    /**
     * @param { number | string | Date } timestamp 
     * @returns { string }
     */
    function getFriendlyNotifTimeString(timestamp) {
        if (!timestamp) return '';
        const messageTime = new Date(timestamp);
        const now = new Date();
        const diffMs = now.getTime() - messageTime.getTime();

        // Less than 1 minute
        if (diffMs < 60000)
            return Translation.tr("Now");

        // Same day - show relative time
        if (messageTime.toDateString() === now.toDateString()) {
            const diffMinutes = Math.floor(diffMs / 60000);
            const diffHours = Math.floor(diffMs / 3600000);

            if (diffHours > 0) {
                return `${diffHours}h`;
            } else {
                return `${diffMinutes}m`;
            }
        }

        // Yesterday
        const yesterday = new Date(now); // the calendar day, not 24 h: a day has 25 when the clock goes back
        yesterday.setDate(yesterday.getDate() - 1);
        if (messageTime.toDateString() === yesterday.toDateString())
            return Translation.tr("Yesterday");

        // Older dates
        return Qt.locale().toString(messageTime, messageTime.getFullYear() === now.getFullYear() ? "d MMMM" : "d MMM yyyy");
    }

    function processNotificationBody(body, appName) {
        let processedBody = body
        
        // Clean Chromium-based browsers notifications - remove first line
        if (appName) {
            const lowerApp = appName.toLowerCase()
            const chromiumBrowsers = [
                "brave", "chrome", "chromium", "vivaldi", "opera", "microsoft edge"
            ]

            if (chromiumBrowsers.some(name => lowerApp.includes(name))) {
                const lines = body.split('\n\n')

                if (lines.length > 1 && lines[0].startsWith('<a')) {
                    processedBody = lines.slice(1).join('\n\n')
                }
            }
        }

        // a picture in the text only from this computer: one from the internet would tell its server that the message was seen
        processedBody = processedBody.replace(/<img\b[^>]*>?/gi, tag => {
            const local = (tag.match(/src\s*=/gi) ?? []).length === 1 && /\ssrc\s*=\s*["']?(file:\/\/\/|\/(?!\/))/i.test(tag);
            return local ? "\n\n" + tag : "";
        });

        // a "<" that begins no tag ("5 < 10", "<3", "a<b and c>d") would swallow the words after it; the same tags as Notifications.bodyLines
        return processedBody.replace(/<(?!\/?(br|a|b|i|u|s|p|em|strong|small|big|sub|sup|span|font|div|img|center|code|tt|pre|blockquote|ul|ol|li|table|tr|td|th|h[1-6]|hr|html|body)(\s+[\w:-]+\s*=[^<>]*|\s*)\/?>)/gi, "&lt;");
    }
}
