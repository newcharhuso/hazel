import QtQuick
import qs.core

// Where the weather is for: nowhere, a city picked from a search, wherever the connection appears to be, or where
// the system's location service says.
Column {
    id: root
    spacing: 6
    readonly property string mode: !Sky.wanted ? "off" : Sky.wanted.precise ? "precise" : Sky.wanted.auto ? "auto" : "city"
    property bool searching: false // "City" pressed, nothing picked yet
    readonly property string shown: searching ? "city" : mode
    property var found: []
    property string problem: ""

    function choose(next) {
        searching = false;
        found = [];
        problem = "";
        if (next === "off") Config.set("weather", null);
        else if (next === "auto") Config.set("weather", { auto: true });
        else if (next === "precise") Config.set("weather", { precise: true, keepOn: false });
        else { searching = true; Qt.callLater(city.grab); }
    }
    function search(name) {
        problem = "Searching…";
        found = [];
        Sky.search(name, results => {
            found = results ?? [];
            problem = !results ? "The search did not get an answer." : results.length ? "" : "No place called \"" + name + "\" was found.";
        });
    }
    function pick(place) {
        Config.set("weather", { name: place.name, latitude: place.latitude, longitude: place.longitude });
        searching = false;
        found = [];
    }

    Row {
        spacing: 4
        Repeater {
            model: [{ label: "Off", value: "off" }, { label: "A city", value: "city" }, { label: "Automatic", value: "auto" }, { label: "Precise", value: "precise" }]
            IconButton {
                required property var modelData
                height: 24
                label: modelData.label
                prominent: root.shown === modelData.value
                outline: !prominent
                onClicked: root.choose(modelData.value)
            }
        }
    }
    component Note: Label { width: root.width; wrapMode: Text.Wrap; elide: Text.ElideNone; font.pixelSize: 11; color: Theme.faded; visible: text !== "" }
    Note {
        text: root.shown === "off" ? "Nothing is fetched and the location is never guessed."
            : root.shown === "auto" ? "Found from your internet address by geojs.io, which is asked only while this is chosen. With a VPN on, the last place found is kept."
            : root.shown === "precise" ? "Found by the location service from nearby Wi-Fi networks, which are sent to BeaconDB. The district is named by OpenStreetMap from a position rounded to about a kilometre."
            : ""
    }
    Switch {
        width: root.width
        visible: root.shown === "precise"
        title: "Keep the location service on"
        detail: on ? "Follows you as you move" : "On only while it checks, every half hour"
        on: Sky.wanted?.keepOn === true
        onClicked: Config.set("weather", { precise: true, keepOn: !on })
    }
    Note { text: root.mode !== "off" && !root.searching ? (Sky.place ? "Shown for " + (Sky.place.name || "the configured position") + "." : "Looking it up…") : "" }
    Note { text: Sky.trouble; color: Theme.error }
    Field {
        id: city
        visible: root.shown === "city"
        hint: "Search a city, then Enter (open-meteo.com)"
        onEntered: text => root.search(text)
        onAbandoned: root.searching = false
    }
    Repeater {
        model: root.shown === "city" ? root.found : []
        Entry {
            required property var modelData
            title: modelData.name
            detail: modelData.region
            onClicked: root.pick(modelData)
        }
    }
    Note { text: root.problem }
}
