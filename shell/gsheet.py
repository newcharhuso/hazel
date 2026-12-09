#!/usr/bin/env python3
"""Google Sheets for the desktop's table widget.

Hazel signs in as a "service account": it has an email address of its own, and sees only the sheets shared with
that address. Its key is the JSON file Google gives out for the account.

    gsheet.py status       {"email": …}, empty without a key
    gsheet.py setup FILE   take over a key file: {"email": …} or {"error": …}
    gsheet.py forget       delete Hazel's copy of the key
    gsheet.py shared       {"email", "sheets": [{"id", "name"}]} or {"email", "error": …}
    gsheet.py link         try the sheet whose link is given as a line on stdin: {"id": …} or {"error": …}

A shared sheet is then read and changed through table.py, as the file "gsheet:ID". A change writes one cell, so
formatting and the other formulas stay as they are.
"""
import base64
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

# Fixed here, not taken from the key file: a doctored one must not be able to send the sign-in elsewhere.
TOKEN = "https://oauth2.googleapis.com/token"
SHEETS = "https://sheets.googleapis.com/v4/spreadsheets"
DRIVE = "https://www.googleapis.com/drive/v3/files"
SCOPE = "https://www.googleapis.com/auth/spreadsheets https://www.googleapis.com/auth/drive.metadata.readonly"
KEY = os.path.expanduser("~/.local/state/hazel/google-key.json")
UNDOS = 20


class Refused(Exception):
    pass


def private(path, value):
    """Writes JSON that only its owner can read."""
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    handle, temporary = tempfile.mkstemp(dir=os.path.dirname(path))  # made readable by the owner only
    with os.fdopen(handle, "w") as file:
        json.dump(value, file)
    os.replace(temporary, path)


def runtime(name):
    return os.path.join(os.environ.get("XDG_RUNTIME_DIR") or tempfile.gettempdir(), "hazel-google", name)


def load(path, otherwise=None):
    try:
        with open(path) as file:
            return json.load(file)
    except (OSError, ValueError):
        return otherwise


def email():
    return (load(KEY) or {}).get("client_email", "")


def setup(path):
    try:
        if os.path.getsize(path) > 1 << 20:
            raise ValueError
        key = load(path)
        if key["type"] != "service_account" or not key["client_email"] or "PRIVATE KEY" not in key["private_key"]:
            raise ValueError
        kept = {"type": key["type"], "client_email": key["client_email"], "private_key": key["private_key"]}
    except (OSError, KeyError, TypeError, ValueError):
        return {"error": "That is not a service account's key file (JSON)."}
    forget()
    private(KEY, kept)
    return {"email": kept["client_email"]}


def forget():
    for path in (KEY, runtime("token.json")):
        try:
            os.unlink(path)
        except FileNotFoundError:
            pass
    return {"email": ""}


def encoded(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=")


def token():
    key = load(KEY)
    if not key:
        raise Refused("No Google key: add a Google Sheet from the desktop's menu to set one up.")
    now = int(time.time())
    kept = load(runtime("token.json"))
    if kept and kept["email"] == key["client_email"] and kept["until"] > now + 60:
        return kept["token"]
    claims = {"iss": key["client_email"], "scope": SCOPE, "aud": TOKEN, "iat": now, "exp": now + 3600}
    unsigned = encoded(b'{"alg":"RS256","typ":"JWT"}') + b"." + encoded(json.dumps(claims).encode())
    # openssl reads the private key from a pipe, so no second copy of it is ever on a disk.
    reading, writing = os.pipe()
    try:
        os.write(writing, key["private_key"].encode())
        os.close(writing)
        done = subprocess.run(["openssl", "dgst", "-sha256", "-sign", f"/dev/fd/{reading}"], input=unsigned,
                              capture_output=True, pass_fds=[reading], timeout=20)
    finally:
        os.close(reading)
    if done.returncode:
        raise Refused("The Google key could not be used.")
    form = {"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
            "assertion": (unsigned + b"." + encoded(done.stdout)).decode()}
    try:
        reply = send(urllib.request.Request(TOKEN, urllib.parse.urlencode(form).encode()))
    except urllib.error.HTTPError:
        raise Refused("Google did not accept the key. Was it deleted, or is the clock wrong?") from None
    private(runtime("token.json"), {"email": key["client_email"], "token": reply["access_token"], "until": now + reply["expires_in"]})
    return reply["access_token"]


def send(request):
    try:
        with urllib.request.urlopen(request, timeout=20) as reply:
            return json.load(reply)
    except urllib.error.HTTPError:
        raise
    except (OSError, ValueError):
        raise Refused("No answer from Google; check the connection.") from None


def call(url, query=None, body=None, method=None):
    if query:
        url += "?" + urllib.parse.urlencode(query, doseq=True)
    request = urllib.request.Request(url, None if body is None else json.dumps(body).encode(), method=method)
    request.add_header("Authorization", "Bearer " + token())
    request.add_header("Content-Type", "application/json")
    try:
        return send(request)
    except urllib.error.HTTPError as error:
        # Only the status and Google's reason are passed on, never what was sent.
        text = error.read(4000).decode(errors="replace")
        if "SERVICE_DISABLED" in text or "accessNotConfigured" in text:
            raise Refused("Turn on the Google Sheets API and the Google Drive API for the key's project.") from None
        if error.code in (403, 404):
            raise Refused(f"No access. Share the sheet with {email()}, as Editor to change it.") from None
        if "not supported for this document" in text:
            raise Refused("That is an Excel file in Drive. Open it, File → Save as Google Sheets, and share that one.") from None
        if error.code == 429:
            raise Refused("Google asks to slow down; it will be tried again.") from None
        raise Refused(f"Google refused ({error.code}).") from None


def shared():
    try:
        found = call(DRIVE, {"q": "mimeType='application/vnd.google-apps.spreadsheet' and trashed=false",
                             "fields": "files(id,name)", "orderBy": "modifiedTime desc", "pageSize": 100,
                             "supportsAllDrives": "true", "includeItemsFromAllDrives": "true"})
    except Refused as why:
        return {"email": email(), "error": str(why)}
    return {"email": email(), "sheets": found.get("files", [])}


def linked(text):
    """A sheet Google does not list can still be opened by its link."""
    link = re.search(r"docs\.google\.com/spreadsheets/(?:u/\d+/)?d/([\w-]{20,})", text[:4000])
    if not link:
        return {"error": "That is not the link of a Google Sheet."}
    try:
        about(link[1], "")
    except Refused as why:
        return {"error": str(why)}
    return {"id": link[1]}


def letters(column):
    name = ""
    while column:
        column, rest = divmod(column - 1, 26)
        name = chr(65 + rest) + name
    return name


def quoted(sheet):
    return "'" + sheet.replace("'", "''") + "'"


def about(ident, sheet):
    """The spreadsheet's name and tabs, and the properties of the one wanted (the first, if it is gone)."""
    found = call(f"{SHEETS}/{ident}", {"fields": "properties.title,sheets.properties(sheetId,title,sheetType,gridProperties)"})
    tabs = [tab["properties"] for tab in found.get("sheets", []) if tab["properties"].get("sheetType", "GRID") == "GRID"]
    if not tabs:
        raise Refused("There is no sheet with cells in it.")
    chosen = next((tab for tab in tabs if tab["title"] == sheet), tabs[0])
    return found["properties"]["title"], [tab["title"] for tab in tabs], chosen


def cells(ident, area):
    found = call(f"{SHEETS}/{ident}", {"ranges": area, "fields": "sheets.data.rowData.values(formattedValue,userEnteredValue,effectiveValue)"})
    return [row.get("values", []) for row in found["sheets"][0].get("data", [{}])[0].get("rowData", [])]


def grid(ident, sheet, most_rows, most_columns):
    """(name, rows, formulas, ticks, tabs, tab, more, editable), rows and columns of the first row's place first."""
    name, tabs, tab = about(ident, sheet)
    size = tab.get("gridProperties", {})
    height, width = size.get("rowCount", 1), size.get("columnCount", 1)
    area = f"{quoted(tab['title'])}!A1:{letters(min(width, most_columns))}{min(height, most_rows + 1)}"
    found = cells(ident, area)
    # A new sheet is a thousand empty rows: cut after the last cell that holds something.
    def full(cell):
        return bool(cell.get("formattedValue") or cell.get("userEnteredValue"))
    last = max((r + 1 for r, row in enumerate(found) if any(map(full, row))), default=1)
    wide = max((c + 1 for row in found[:last] for c, cell in enumerate(row) if full(cell)), default=1)
    more = (height > most_rows + 1 and last == most_rows + 1) or (width > most_columns and wide == most_columns)
    rows, formulas, ticks = [], {}, {}
    for r in range(last):
        row = found[r] if r < len(found) else []
        rows.append([(row[c].get("formattedValue", "") if c < len(row) else "") for c in range(wide)])
        for c, cell in enumerate(row[:wide]):
            where = f"{r - 1},{c}"
            if "formulaValue" in cell.get("userEnteredValue", {}):
                formulas[where] = cell["userEnteredValue"]["formulaValue"]
            if r and "boolValue" in cell.get("effectiveValue", {}):
                ticks[where] = cell["effectiveValue"]["boolValue"]
    editable = call(f"{DRIVE}/{ident}", {"fields": "capabilities/canEdit", "supportsAllDrives": "true"})
    return name, rows, formulas, ticks, tabs, tab["title"], more, editable.get("capabilities", {}).get("canEdit", False)


def history(ident):
    path = runtime("undo-" + "".join(c for c in ident if c.isalnum() or c in "-_") + ".json")
    return path, load(path, [])


def one(ident, tab, row, column):
    """One cell (row and column from 1): what is typed in it, what it shows, and how an edit names it."""
    found = cells(ident, f"{quoted(tab)}!{letters(column)}{row}")
    cell = found[0][0] if found and found[0] else {}
    value = cell.get("userEnteredValue")
    return value, cell.get("formattedValue", ""), (value or {}).get("formulaValue") or cell.get("formattedValue", "")


def change(ident, wanted, shown):
    """Applies {"op": "set" | "undo", …}; `shown` is how the widget shows a cell's text."""
    path, entries = history(ident)
    if wanted["op"] == "undo":
        if not entries:
            raise Refused("There is nothing to undo.")
        last = entries.pop()
        _, tabs, tab = about(ident, last["sheet"])
        if tab["title"] != last["sheet"] or one(ident, last["sheet"], last["row"], last["column"])[2] != last["after"]:
            private(path, entries)
            raise Refused("The cell was changed elsewhere since, so it was not undone.")
        area = {"sheetId": tab["sheetId"], "startRowIndex": last["row"] - 1, "endRowIndex": last["row"],
                "startColumnIndex": last["column"] - 1, "endColumnIndex": last["column"]}
        was = {} if last["before"] is None else {"userEnteredValue": last["before"]}
        call(f"{SHEETS}/{ident}:batchUpdate", body={"requests": [{"updateCells": {
            "range": area, "rows": [{"values": [was]}], "fields": "userEnteredValue"}}]})
        private(path, entries)
        return
    if wanted["op"] != "set":
        raise Refused("Rows and columns of a Google Sheet are added in Google Sheets.")
    sheet, row, column = wanted["sheet"], wanted["row"] + 2, wanted["column"] + 1
    before, formatted, current = one(ident, sheet, row, column)
    if (current if current.startswith("=") else shown(current)) != wanted["was"]:
        raise Refused("The sheet changed meanwhile; nothing was saved.")
    if not current.startswith("=") and formatted != wanted["was"]:
        raise Refused("This cell has several lines or is very long; edit it in Google Sheets.")
    address = urllib.parse.quote(f"{quoted(sheet)}!{letters(column)}{row}", safe="")
    call(f"{SHEETS}/{ident}/values/{address}", {"valueInputOption": "USER_ENTERED"}, {"values": [[wanted["value"]]]}, "PUT")
    after = one(ident, sheet, row, column)[2]
    private(path, (entries + [{"sheet": sheet, "row": row, "column": column, "before": before, "after": after}])[-UNDOS:])


if __name__ == "__main__":
    command = sys.argv[1:]
    if command == ["status"]:
        print(json.dumps({"email": email()}))
    elif len(command) == 2 and command[0] == "setup":
        print(json.dumps(setup(command[1])))
    elif command == ["forget"]:
        print(json.dumps(forget()))
    elif command == ["shared"]:
        print(json.dumps(shared()))
    elif command == ["link"]:
        print(json.dumps(linked(sys.stdin.readline())))
    else:
        sys.exit(__doc__)
