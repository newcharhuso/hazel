#!/usr/bin/env python3
"""Print the installed desktop applications as JSON."""
import configparser, glob, json, os

dirs = [os.path.expanduser("~/.local/share"), "/var/lib/flatpak/exports/share",
        os.path.expanduser("~/.local/share/flatpak/exports/share"), "/usr/local/share", "/usr/share"]
seen, apps = set(), []
for base in dirs:
    for path in glob.glob(base + "/applications/*.desktop"):
        ident = os.path.basename(path)[:-8]
        if ident in seen:
            continue
        seen.add(ident)
        parser = configparser.ConfigParser(interpolation=None, strict=False)
        try:
            parser.read(path, encoding="utf-8")
            entry = parser["Desktop Entry"]
        except Exception:
            continue
        if entry.get("Type") != "Application" or "true" in (entry.get("NoDisplay"), entry.get("Hidden")):
            continue
        apps.append({"id": ident, "name": entry.get("Name", ident), "icon": entry.get("Icon", ""),
                     "detail": entry.get("GenericName") or entry.get("Comment", "")})
print(json.dumps(sorted(apps, key=lambda a: a["name"].lower())))
