import QtQuick

// A step in the volume, from the keys, the wheel or anywhere else, stops at 100% before it goes past.
QtObject {
    property bool on: true // "volumeStop": false lets steps go straight past
    property real last: -1
    property double reached: 0 // when the stop was last made
    property double tried: 0   // when the volume was last pushed against it
    readonly property int pause: 750  // longer than the usual delay before a held key repeats
    readonly property int stream: 120 // closer together than this, the pushes are one held key

    // Whether the change just made to this node's audio was taken back to 100%.
    function holds(audio) {
        const now = audio.volume, was = last, time = Date.now();
        last = now;
        if (!on || was < 0 || Math.abs(now - was) > 0.11) return false; // set outright, not stepped
        // Hardware may give back a hair less than the 100% it was set to; that still counts as standing there.
        const arriving = was < 0.992 && now >= 0.995;
        const passing = now > 1.005 && was >= 0.992 && was <= 1.005;
        const falling = was > 1.005 && now < 0.995;
        // Held back right after arriving, and for as long as a held key keeps pushing. Pushes that were held
        // back do not start the pause anew, or tapping the key would never get past.
        const held = passing && (time - reached < pause || time - tried < stream);
        if (arriving) reached = time;
        if (arriving || passing) tried = time;
        if (!(falling || held || (arriving && now > 1.005))) return false;
        last = 1;
        audio.volume = 1;
        return true;
    }
}
