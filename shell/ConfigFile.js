.pragma library

// The text of a "key = value" file with [sections], with one value changed. Comments and every other line
// stay as they are. section "" is the part above the first section.
function set(text, section, key, value) {
    const written = key + " = " + (typeof value === "string" ? '"' + value.replace(/"/g, "") + '"' : String(value));
    const lines = text.split("\n");
    const name = new RegExp("^\\s*" + key + "\\s*=");
    let current = "", end = -1;
    for (let i = 0; i < lines.length; i++) {
        const header = /^\s*\[([^\]]*)\]/.exec(lines[i]);
        if (header) current = header[1].trim();
        if (current !== section) continue;
        if (name.test(lines[i])) { lines[i] = written; return lines.join("\n"); }
        if (lines[i].trim() !== "") end = i;
    }
    if (end >= 0) lines.splice(end + 1, 0, written);
    else if (section === "") lines.unshift(written);
    else lines.push("[" + section + "]", written, "");
    return lines.join("\n");
}
