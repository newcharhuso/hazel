.pragma library

// A Tabler weather icon for a WMO weather code.
function glyph(code, day) {
    if (code === 0) return day ? 0xEB30 : 0xEAF8;
    if (code <= 3) return 0xEA76;
    if (code <= 48) return 0xEC30;
    if (code >= 95) return 0xEA74;
    if ((code >= 71 && code <= 77) || code === 85 || code === 86) return 0xEA73;
    return 0xEA72;
}

// The same code in words.
function words(code) {
    if (code === 0) return "Clear";
    if (code <= 2) return "Partly cloudy";
    if (code === 3) return "Overcast";
    if (code <= 48) return "Fog";
    if (code <= 57) return "Drizzle";
    if (code <= 67) return "Rain";
    if (code <= 77) return "Snow";
    if (code <= 82) return "Showers";
    if (code <= 86) return "Snow showers";
    return "Thunderstorm";
}
