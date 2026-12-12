import QtQuick
import Quickshell
import qs.core
import qs.widgets

// The network menu's other VPNs: one row each. As with Mullvad's card, only the button connects or disconnects,
// so a stray click on a row never drops a tunnel.
Column {
    id: root
    spacing: 6
    property bool adding: false
    property bool server: false // adding a sign-in server, whose form stays folded until chosen
    onAddingChanged: if (!adding) server = false
    property string protocol: "anyconnect"
    property string removing: "" // asked once to remove
    Component.onCompleted: { Tunnels.error = ""; Tunnels.watching++; Tunnels.refresh(); }
    Component.onDestruction: Tunnels.watching--

    // By key, so that a row, and what is half typed into it, stays while its state is read again.
    Repeater {
        model: ScriptModel { values: Tunnels.others.map(v => v.key) }
        Rectangle {
            id: cell
            required property string modelData
            readonly property var vpn: Tunnels.others.find(v => v.key === modelData) ?? ({})
            readonly property var signIn: Tunnels.signIn?.key === modelData ? Tunnels.signIn : null
            readonly property bool live: vpn.state === "connected" || vpn.state === "connecting"
            readonly property bool working: Tunnels.working === modelData
            readonly property bool unready: vpn.state === "setup"
            readonly property bool mine: modelData.startsWith("nm:") // a NetworkManager one, which can be removed here
            width: root.width
            height: inside.height
            radius: Theme.round(10)
            color: Theme.alpha(Theme.ink, vpn.state === "connected" ? 0.16 : 0.06)
            border.width: 1
            border.color: Theme.alpha(Theme.ink, vpn.state === "connected" ? 0.3 : 0.08)
            Column {
                id: inside
                width: parent.width
                Entry {
                    color: "transparent"
                    border.width: 0
                    clickable: false
                    code: cell.vpn.state === "connected" ? 0xEB22 : cell.vpn.state === "disconnected" ? 0xECF8 : 0xEB24
                    title: cell.vpn.name ?? ""
                    detail: cell.signIn ? cell.signIn.status ?? "Sign in below" : cell.working ? "Working…" : cell.vpn.detail || [cell.vpn.kind,
                        cell.vpn.state === "connected" ? "Connected" : cell.vpn.state === "connecting" ? "Connecting…" : "Disconnected"].filter(x => x).join("  ·  ")
                    IconButton {
                        visible: cell.mine && !cell.live && !cell.signIn
                        code: 0xEB41
                        danger: root.removing === cell.modelData
                        onClicked: {
                            if (root.removing !== cell.modelData) { root.removing = cell.modelData; return; }
                            root.removing = "";
                            Tunnels.remove(cell.modelData);
                        }
                    }
                    // Cloudflare's terms, to be read before the button that accepts them.
                    IconButton { visible: cell.unready && cell.modelData === "warp"; code: 0xEA99; onClicked: Quickshell.execDetached(["xdg-open", "https://www.cloudflare.com/application/terms/"]) }
                    IconButton {
                        label: cell.signIn ? "Cancel" : cell.unready ? "Accept terms" : cell.live ? "Disconnect" : "Connect"
                        outline: true
                        enabled: Tunnels.working === ""
                        onClicked: cell.signIn ? Tunnels.cancelSignIn() : cell.unready ? Tunnels.setUp(cell.modelData) : Tunnels.switchTo(cell.modelData, !cell.live)
                    }
                }
                // The server's question, answered right here.
                Column {
                    x: 8
                    width: parent.width - 16
                    spacing: 4
                    bottomPadding: 8
                    visible: cell.signIn?.ask !== undefined
                    Rectangle { width: parent.width; height: 1; color: Theme.line }
                    Label { width: parent.width; visible: text !== ""; text: cell.signIn?.note ?? ""; textFormat: Text.PlainText; wrapMode: Text.Wrap; elide: Text.ElideNone; font.pixelSize: 10; color: Theme.faded }
                    Label { width: parent.width; text: cell.signIn?.ask ?? ""; textFormat: Text.PlainText; wrapMode: Text.Wrap; elide: Text.ElideNone; font.pixelSize: 12 }
                    Repeater {
                        model: cell.signIn?.options ?? []
                        Entry {
                            required property string modelData
                            height: 28
                            title: modelData
                            onClicked: Tunnels.answer(modelData)
                        }
                    }
                    Field {
                        id: reply
                        visible: (cell.signIn?.options?.length ?? 0) === 0
                        secret: cell.signIn?.secret ?? false
                        hint: "Type it, then Enter"
                        onEntered: text => Tunnels.answer(text)
                        onAbandoned: Tunnels.cancelSignIn()
                        readonly property string asked: cell.signIn?.ask ?? ""
                        onAskedChanged: { clear(); if (asked && visible) Qt.callLater(grab); }
                        Component.onCompleted: if (asked && visible) Qt.callLater(grab)
                    }
                }
                Label {
                    x: 10; width: parent.width - 20
                    visible: Tunnels.error !== "" && Tunnels.errorKey === cell.modelData
                    text: Tunnels.error
                    textFormat: Text.PlainText
                    bottomPadding: 8
                    wrapMode: Text.Wrap; elide: Text.ElideNone; font.pixelSize: 11; color: Theme.error
                }
            }
        }
    }
    Label { width: parent.width; visible: root.removing !== ""; text: "Press the red button again to delete that connection."; wrapMode: Text.Wrap; font.pixelSize: 11; color: Theme.faded }
    Entry {
        height: 30
        visible: Tunnels.canAdd
        code: 0xEB0B
        title: "Add a VPN"
        selected: root.adding
        onClicked: root.adding = !root.adding
    }
    Column {
        width: parent.width
        spacing: 4
        visible: root.adding
        Entry {
            title: "From a file"
            detail: "WireGuard (.conf) or OpenVPN (.ovpn)"
            clickable: Tunnels.working === ""
            onClicked: Tunnels.bring()
        }
        // A work or university server (Cisco AnyConnect and the like): only its address is needed.
        Entry {
            visible: Tunnels.canSignIn
            title: "Work or university server"
            detail: "AnyConnect, GlobalProtect and the like"
            selected: root.server
            onClicked: { root.server = !root.server; if (root.server) Qt.callLater(address.grab); }
        }
        Row {
            visible: Tunnels.canSignIn && root.server
            spacing: 4
            Repeater {
                model: [{ label: "AnyConnect", value: "anyconnect" }, { label: "GlobalProtect", value: "gp" }, { label: "Fortinet", value: "fortinet" }, { label: "Pulse", value: "pulse" }]
                IconButton {
                    required property var modelData
                    height: 24
                    label: modelData.label
                    prominent: root.protocol === modelData.value
                    outline: !prominent
                    onClicked: root.protocol = modelData.value
                }
            }
        }
        Field {
            id: address
            visible: Tunnels.canSignIn && root.server
            hint: "Server address, then Enter"
            onEntered: text => Tunnels.add(root.protocol, text)
        }
        Label { width: parent.width; leftPadding: 4; text: "Tailscale, WARP and other VPN programs show up by themselves once installed."; wrapMode: Text.Wrap; font.pixelSize: 11; color: Theme.faded }
    }
    Label { width: parent.width; visible: Tunnels.error !== "" && !Tunnels.others.some(v => v.key === Tunnels.errorKey); text: Tunnels.error; wrapMode: Text.Wrap; font.pixelSize: 11; color: Theme.error }
}
