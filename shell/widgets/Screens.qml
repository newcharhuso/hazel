import QtQuick

// Night light, then brightness.
Column {
    id: root

    required property var bar
    width: parent ? parent.width : 0
    spacing: 4
    NightLight { bar: root.bar }
    Brightness { bar: root.bar }
}
