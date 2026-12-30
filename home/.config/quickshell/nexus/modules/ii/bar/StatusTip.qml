import qs.services
import qs.modules.common.widgets

// The status icons of the bar in words, for the bar across and the one at the side
PopupToolTip {
    text: {
        const p = [];
        p.push(Network.statusText);
        if (BluetoothStatus.available)
            p.push(BluetoothStatus.connected ? Translation.tr("Bluetooth connected")
                : BluetoothStatus.enabled ? Translation.tr("Bluetooth on") : Translation.tr("Bluetooth off"));
        if (Audio.sink?.audio?.muted ?? false) p.push(Translation.tr("Sound muted"));
        if (Audio.mic?.muted ?? false) p.push(Translation.tr("Microphone muted"));
        if (Notifications.silent) p.push(Notifications.dndText);
        else if (Notifications.unread > 0) p.push(Translation.tr("%1 unread").arg(Notifications.unread));
        return p.join(" · ");
    }
}
