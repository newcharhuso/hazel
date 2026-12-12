import QtQuick

// Same surface as the Hazel sidebar cards.
Rectangle {
    property var theme: null // the lock's Theme, which has the colours for the theme in use
    radius: theme ? theme.radius : 18
    color: theme ? theme.surface : Qt.rgba(28 / 255, 26 / 255, 12 / 255, 0.74)
    border.width: 1
    border.color: theme ? theme.line : Qt.rgba(1, 247 / 255, 233 / 255, 0.14)
}
