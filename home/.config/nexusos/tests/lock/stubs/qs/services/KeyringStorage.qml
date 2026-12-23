pragma Singleton
import QtQuick
QtObject { property int fetches: 0; function fetchKeyringData() { fetches++; } }
