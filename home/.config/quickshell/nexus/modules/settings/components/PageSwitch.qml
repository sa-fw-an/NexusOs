import qs.services.dashboard

// One page of the Dashboard: in the list at its left, or not.
SettingsSwitchRow {
    property string page
    checked: Dashboard.chosen.includes(page)
    onToggled: v => Dashboard.setPage(page, v)
}
