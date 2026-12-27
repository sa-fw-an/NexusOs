pragma Singleton
import QtQuick
import qs.services

QtObject {
    function t(text: string): string { return Translation.tr(text) }
    function date(when: var, format: string): string { return Qt.locale().toString(when, format) }
    // Monday first, one letter each
    readonly property var weekdays: [1, 2, 3, 4, 5, 6, 0].map(day => Qt.locale().dayName(day, Locale.NarrowFormat))
    function initial(when: var): string { return weekdays[(when.getDay() + 6) % 7] }
    // the days of a month in whole weeks from Monday, 0 where there is none
    function cells(when: var): var {
        const shift = (new Date(when.getFullYear(), when.getMonth(), 1).getDay() + 6) % 7
        const total = new Date(when.getFullYear(), when.getMonth() + 1, 0).getDate()
        return Array.from({ length: Math.ceil((shift + total) / 7) * 7 }, (_, i) => i < shift || i >= shift + total ? 0 : i - shift + 1)
    }
}
