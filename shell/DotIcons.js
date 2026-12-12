.pragma library

// Dot-matrix weather pictures (Nothing's look): each is rows of X (lit) and . (dark), 11 dots wide.
var CLOUD = [
    "...XXX.....",
    "..XXXXX.XX.",
    ".XXXXXXXXXX",
    "XXXXXXXXXXX",
    "XXXXXXXXXXX",
    ".XXXXXXXXX."
];
var pictures = {
    cloud: CLOUD,
    rain: CLOUD.concat(["...........", "..X..X..X..", ".X..X..X..."]),
    snow: CLOUD.concat(["...........", ".X..X..X...", "..X..X..X.."]),
    storm: CLOUD.concat(["....XX.....", "...XX......", "..XXXX.....", "....X......"]),
    fog: [
        "..XXXXXXX..", "...........", ".XXXXXXXXX.", "...........", "XXXXXXXXXXX", "...........", "..XXXXXXX.."
    ],
    sun: [
        "....X.X....", ".X..X.X..X.", "...XXXXX...", "..XXXXXXX..", ".XXXXXXXXX.",
        "X.XXXXXXX.X", "..XXXXXXX..", "...XXXXX...", ".X..X.X..X.", "....X.X...."
    ],
    moon: [
        "...XXXX....", "..XXX......", ".XXX.......", ".XXX.......", ".XXX.......", ".XXX.......", "..XXX......", "...XXXXXX..", ".....XXX..."
    ],
    partly: [
        "..X.........", ".X..XXX.....", "..XXXXXXX.XX", ".XXXXXXXXXXX", ".XXXXXXXXXXX", "..XXXXXXXXX."
    ]
};

// The picture for a WMO weather code, like WeatherIcons.glyph.
function forCode(code, day) {
    if (code === 0) return pictures[day ? "sun" : "moon"];
    if (code <= 2) return pictures.partly;
    if (code === 3) return pictures.cloud;
    if (code <= 48) return pictures.fog;
    if (code >= 95) return pictures.storm;
    if ((code >= 71 && code <= 77) || code === 85 || code === 86) return pictures.snow;
    return pictures.rain;
}
