pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The weather, from Open-Meteo (no account needed), for the place named in the config:
//   "weather": { "name": "…", "latitude": 0.0, "longitude": 0.0 }   or just   { "name": "a city" }
// Nothing is fetched without it; the location is never guessed.
Singleton {
    id: root

    property var now: null // { location_name, current, forecast_days }
    property var place: null
    readonly property var wanted: Config.values.weather ?? null
    readonly property string cache: Config.cacheDir + "/weather.json"

    onWantedChanged: {
        if (!wanted) { place = null; now = null; return; }
        if (wanted.latitude !== undefined) place = wanted;
        else if (wanted.name) get("https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(wanted.name), r => {
            const hit = r.results?.[0];
            if (hit) place = { name: hit.name + ", " + hit.country, latitude: hit.latitude, longitude: hit.longitude };
        });
    }
    onPlaceChanged: refresh()

    function get(url, done) {
        const request = new XMLHttpRequest();
        request.onreadystatechange = () => {
            if (request.readyState !== XMLHttpRequest.DONE) return;
            try {
                if (request.status === 200) { done(JSON.parse(request.responseText)); return; }
            } catch (e) { console.warn("Weather:", e); }
            retry.restart();
        };
        request.open("GET", url);
        request.send();
    }
    function refresh() {
        if (!place) return;
        const url = "https://api.open-meteo.com/v1/forecast?timezone=auto&forecast_days=6"
            + `&latitude=${place.latitude}&longitude=${place.longitude}`
            + "&current=temperature_2m,weather_code,is_day&daily=weather_code,temperature_2m_max,temperature_2m_min";
        get(url, r => {
            const d = r.daily;
            now = {
                location_name: place.name ?? "",
                current: { temperature_c: r.current.temperature_2m, weather_code: r.current.weather_code, is_day: r.current.is_day === 1 },
                forecast_days: d.time.map((t, i) => ({ date_iso: t, weather_code: d.weather_code[i],
                    temperature_max_c: d.temperature_2m_max[i], temperature_min_c: d.temperature_2m_min[i] }))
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
    Timer { id: retry; interval: 120000; onTriggered: root.refresh() }
    Timer { interval: 1800000; running: root.place !== null; repeat: true; onTriggered: root.refresh() }
}
