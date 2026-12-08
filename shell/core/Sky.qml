pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The weather, from Open-Meteo (no account needed), for the place named in the config:
//   "weather": { "name": "…", "latitude": 0.0, "longitude": 0.0 }   or just   { "name": "a city" }
// or, only if asked for, for wherever the internet address appears to be:   { "auto": true }
// or for where the system's location service says (locate.py):   { "precise": true, "keepOn": false }
// Nothing is fetched without it; the location is never guessed otherwise.
Singleton {
    id: root

    property var now: null // { location_name, current, hours, forecast_days, updated }
    property bool failed: false // the last fetch brought nothing
    property var place: null
    readonly property string asked: JSON.stringify(Config.values.weather ?? null)
    readonly property var wanted: JSON.parse(asked)
    property string before: ""
    property string trouble: "" // why the named place gives no weather
    readonly property string cache: Config.cacheDir + "/weather.json"

    onWantedChanged: {
        trouble = "";
        watch();
        // another place than before: what is shown is no longer about it
        if (before !== "" && before !== "null") { place = null; now = null; }
        before = asked;
        if (!wanted) { place = null; now = null; return; }
        look();
    }
    function look() {
        if (!wanted) return;
        if (wanted.auto || wanted.precise) {
            // What was found before is shown at once; a new look waits until it is known whether a VPN is up.
            const kept = remembered();
            if (kept) { place = Object.assign({}, kept); relocate.restart(); }
            else locate();
            return;
        }
        if (wanted.latitude !== undefined) { place = wanted; return; }
        const name = wanted.name;
        if (name) get("https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(name), r => {
            if (wanted?.name !== name) return;
            const hit = r.results?.[0];
            if (hit) place = { name: hit.name + ", " + hit.country, latitude: hit.latitude, longitude: hit.longitude };
            else trouble = "No place called \"" + name + "\" was found.";
        });
    }
    onPlaceChanged: refresh()

    // The place last found the way that is chosen now.
    function remembered() {
        const spot = Store.spot;
        return spot?.latitude !== undefined && (spot.by ?? "auto") === (wanted?.precise ? "precise" : "auto") ? spot : null;
    }
    function keep(spot) {
        Store.spot = spot;
        Store.save();
        place = Object.assign({}, spot);
    }

    // The location service is asked each time and let go of again, or watched if it is to stay on.
    readonly property string locator: Quickshell.shellDir + "/locate.py"
    function watch() { watcher.running = wanted?.precise === true && wanted.keepOn === true; }
    function placed(line) {
        if (!wanted?.precise) return;
        let found;
        try { found = JSON.parse(line); } catch (e) { return; }
        if (found.error) { trouble = found.error; return; }
        const rough = found.accuracy > 5000;
        trouble = rough ? "Only found roughly, within " + Math.round(found.accuracy / 1000) + " km." : "";
        if (rough && remembered()) place = Object.assign({}, remembered());
        else keep({ name: found.name, latitude: found.latitude, longitude: found.longitude, by: "precise" });
    }
    Process { id: finder; command: ["python3", root.locator]; stdout: SplitParser { onRead: line => root.placed(line) } }
    Process { id: watcher; command: ["python3", root.locator, "--watch"]; stdout: SplitParser { onRead: line => root.placed(line) } }

    // Through a VPN the address is the VPN's, so the place found without one is kept.
    function locate() {
        if (wanted?.precise) {
            if (wanted.keepOn) watch();
            else finder.running = true;
            return;
        }
        if (!wanted?.auto) return;
        if (Tunnels.connected && remembered()) { place = Object.assign({}, remembered()); return; }
        get("https://get.geojs.io/v1/ip/geo.json", r => {
            if (!wanted?.auto) return;
            const latitude = Number(r.latitude), longitude = Number(r.longitude);
            if (r.latitude === undefined || !isFinite(latitude) || !isFinite(longitude)) { trouble = "Your location could not be worked out."; return; }
            trouble = "";
            keep({ name: [r.city, r.country].filter(x => x).join(", "), latitude: latitude, longitude: longitude, by: "auto" });
        });
    }
    Timer { id: relocate; interval: 8000; onTriggered: root.locate() }
    Connections { target: Tunnels; function onConnectedChanged() { if (!Tunnels.connected && root.wanted?.auto) relocate.restart(); } }
    // Fetch again, finding the place again first where that is how it is chosen.
    function update() {
        // A watched place is already current: only the weather is fetched.
        if (wanted?.precise && wanted.keepOn && watcher.running) refresh();
        else if (wanted?.auto || wanted?.precise) locate();
        else if (place) refresh();
        else look();
    }

    // Places of that name, or null if the search got no answer.
    function search(name, done) {
        const request = new XMLHttpRequest();
        request.onreadystatechange = () => {
            if (request.readyState !== XMLHttpRequest.DONE) return;
            let found = null;
            try {
                if (request.status === 200) found = (JSON.parse(request.responseText).results ?? []).map(r => ({
                    name: [r.name, r.country].filter(x => x).join(", "), region: [r.admin1, r.admin2].filter(x => x && x !== r.name).join(", "),
                    latitude: r.latitude, longitude: r.longitude }));
            } catch (e) { console.warn("Weather:", e); }
            done(found);
        };
        request.open("GET", "https://geocoding-api.open-meteo.com/v1/search?count=6&name=" + encodeURIComponent(name));
        request.send();
    }

    function get(url, done) {
        const request = new XMLHttpRequest();
        request.onreadystatechange = () => {
            if (request.readyState !== XMLHttpRequest.DONE) return;
            try {
                if (request.status === 200) { done(JSON.parse(request.responseText)); return; }
            } catch (e) { console.warn("Weather:", e); }
            failed = true;
            retry.restart();
        };
        request.open("GET", url);
        request.send();
    }
    function refresh() {
        if (!place) return;
        const url = "https://api.open-meteo.com/v1/forecast?timezone=auto&forecast_days=7&forecast_hours=24"
            + `&latitude=${place.latitude}&longitude=${place.longitude}`
            + "&current=temperature_2m,weather_code,is_day,apparent_temperature,relative_humidity_2m,wind_speed_10m"
            + "&hourly=temperature_2m,weather_code,is_day,precipitation_probability"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunrise,sunset";
        const asked = place;
        get(url, r => {
            if (place !== asked) return; // changed or taken away since
            const d = r.daily, h = r.hourly, c = r.current;
            failed = false;
            now = {
                location_name: place.name ?? "",
                current: { temperature_c: c.temperature_2m, weather_code: c.weather_code, is_day: c.is_day === 1,
                    feels_c: c.apparent_temperature, humidity: c.relative_humidity_2m, wind_kmh: c.wind_speed_10m },
                hours: h.time.map((t, i) => ({ time: t, temperature_c: h.temperature_2m[i], weather_code: h.weather_code[i],
                    is_day: h.is_day[i] === 1, rain: h.precipitation_probability[i] ?? 0 })),
                updated: Date.now(),
                forecast_days: d.time.map((t, i) => ({ date_iso: t, weather_code: d.weather_code[i],
                    temperature_max_c: d.temperature_2m_max[i], temperature_min_c: d.temperature_2m_min[i],
                    rain: d.precipitation_probability_max[i] ?? 0, sunrise: d.sunrise[i], sunset: d.sunset[i] }))
            };
            saved.setText(JSON.stringify({ snapshot: Object.assign({ valid: true }, now) })); // the lock screen reads it too
        });
    }

    // The last answer, shown until the next one arrives.
    FileView {
        id: saved
        path: root.cache
        printErrors: false
        onLoaded: {
            if (root.now || !root.wanted) return;
            try { root.now = JSON.parse(text()).snapshot ?? null; } catch (e) {}
        }
    }
    Timer { id: retry; interval: 120000; onTriggered: root.update() }
    Timer { interval: 1800000; running: root.place !== null; repeat: true; onTriggered: root.update() }
}
