import QtQuick
import qs.core

// A row that is either on or off.
Entry {
    property bool on: false
    height: detail ? 48 : 30
    code: on ? 0xEB28 : 0xEB2C
}
