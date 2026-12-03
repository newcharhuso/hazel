pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Polkit

// The session's polkit authentication agent, unless another one is wanted ("polkit": false): flow is the
// request waiting for a password. The sidebar shows it.
Singleton {
    id: root
    readonly property var flow: agent.item?.isActive ? agent.item.flow : null
    function refuse() { flow?.cancelAuthenticationRequest(); }

    LazyLoader {
        id: agent
        active: Config.standalone && Config.loaded && Config.values.polkit !== false
        PolkitAgent { onIsRegisteredChanged: console.info("Polkit agent registered:", isRegistered) }
    }
}
