pragma Singleton
import QtQuick
import qs.services

QtObject {
    function t(text: string): string { return Translation.tr(text) }
    function date(when: var, format: string): string { return Qt.locale().toString(when, format) }
    readonly property int weekStart: DateTime.calendarLocale.firstDayOfWeek % 7 // 0 = Sunday
    // one letter each, from the first day of the week
    readonly property var weekdays: [0, 1, 2, 3, 4, 5, 6].map(day => Qt.locale().dayName((weekStart + day) % 7, Locale.NarrowFormat))
    function initial(when: var): string { return Qt.locale().dayName(when.getDay(), Locale.NarrowFormat) }
    // the days of a month in whole weeks, 0 where there is none
    function cells(when: var): var {
        const shift = (new Date(when.getFullYear(), when.getMonth(), 1).getDay() - weekStart + 7) % 7
        const total = new Date(when.getFullYear(), when.getMonth() + 1, 0).getDate()
        return Array.from({ length: Math.ceil((shift + total) / 7) * 7 }, (_, i) => i < shift || i >= shift + total ? 0 : i - shift + 1)
    }
}
