#!/usr/bin/env python3
"""CSV and Excel files for the desktop's table widget; Google Sheets go through here too, as "gsheet:ID" (gsheet.py).

    table.py pick [md|json]
                         ask for a table, a Markdown note or a key file: prints {"file": "…"}, {"file": ""} if none was chosen, or {"error": …}
    table.py read FILE [SHEET]
                         prints {"columns", "rows", "chars", "numeric", "ticks", "more", "locked", "undo"} or {"error": …};
                         "ticks" {"row,column": true|false} are the cells shown as tickboxes: the boolean ones
                         of a workbook, or those a CSV holds as TRUE or FALSE, as spreadsheets export them;
                         for Excel also {"book": true, "sheets", "sheet", "formulas": {"row,column": "=…"}}
    table.py edit FILE   one change as a line of JSON on stdin, then prints what "read" would, or {"error": …}:
                         {"op": "set", "row", "column", "value", "was"}  (row -1 is the headings)
                         {"op": "insert-row" | "delete-row" | "insert-column" | "delete-column", "row" | "column"}
                         {"op": "undo"}
                         Excel files (see xlsx.py) take only "set", with "sheet", and "undo".

A change rewrites only the records it touches, keeping the file's encoding, separator and line endings. The file
as it was before each change is kept in the runtime directory, for undoing until logout.
"""
import contextlib
import csv
import hashlib
import io
import json
import os
import re
import stat
import sys
import tempfile
import zipfile

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import choose  # noqa: E402
import gsheet  # noqa: E402
import xlsx  # noqa: E402

BYTES = 20 << 20
ROWS = 5000
COLUMNS = 100
CELLS = 150000
LENGTH = 500  # characters of one cell
UNDOS = 20


def pick(kind="table"):
    wanted = {"md": ("Notes", "*.md *.markdown *.txt"), "json": ("Key files", "*.json")}.get(kind, ("Tables", "*.csv *.tsv *.xlsx *.xlsm"))
    found = choose.files("Choose a file", [wanted])
    if found is None:
        return {"error": "No file chooser: set up a desktop portal, or install zenity or kdialog."}
    return {"file": found[0] if found else ""}


def separator(text, name):
    """The character that gives the first lines the most even number of columns."""
    if name.lower().endswith(".tsv"):
        return "\t"
    best, score = ",", (0, 0)
    for mark in (",", ";", "\t", "|"):
        try:
            widths = [len(row) for _, row in zip(range(50), csv.reader(io.StringIO(text[:65536]), delimiter=mark)) if row]
        except csv.Error:
            continue
        if widths:
            usual = max(set(widths), key=widths.count)
            found = (widths.count(usual) / len(widths), usual) if usual > 1 else (0, 0)
            if found > score:
                best, score = mark, found
    return best


def shown(cell):
    """A cell as the widget shows it."""
    return " ".join(cell[:LENGTH].splitlines())


Refused = xlsx.Refused


def workbook(path):
    return path.lower().endswith((".xlsx", ".xlsm"))


def history(path):
    """Where the earlier states of a file are kept: (folder, list of {"copy", "after"})."""
    base = os.environ.get("XDG_RUNTIME_DIR") or tempfile.gettempdir()
    folder = os.path.join(base, "hazel-tables", hashlib.sha256(os.path.realpath(path).encode()).hexdigest()[:24])
    try:
        with open(folder + "/index.json") as file:
            return folder, json.load(file)
    except (OSError, ValueError):
        return folder, []


def digest(data):
    return hashlib.sha256(data).hexdigest()


def replace(path, data):
    """Writes the whole file at once, so that it is never left half written."""
    target = os.path.realpath(path)
    mode = stat.S_IMODE(os.stat(target).st_mode)
    if not os.access(target, os.W_OK):
        raise Refused("The file is read only.")
    handle, temporary = tempfile.mkstemp(dir=os.path.dirname(target), prefix=".hazel-")
    try:
        with os.fdopen(handle, "wb") as file:
            file.write(data)
        os.chmod(temporary, mode)
        os.replace(temporary, target)
    except BaseException:
        os.unlink(temporary)
        raise


def remember(path, before, after):
    folder, entries = history(path)
    os.makedirs(folder, mode=0o700, exist_ok=True)
    number = 1 + max((entry["copy"] for entry in entries), default=0)
    with open(f"{folder}/{number}", "wb") as file:
        file.write(before)
    entries.append({"copy": number, "after": digest(after)})
    for old in entries[:-(UNDOS if len(before) < 1 << 20 else 3)]:
        entries.remove(old)
        with contextlib.suppress(OSError):
            os.unlink(f"{folder}/{old['copy']}")
    with open(folder + "/index.json", "w") as file:
        json.dump(entries, file)


def undo(path, data):
    folder, entries = history(path)
    if not entries:
        raise Refused("There is nothing to undo.")
    last = entries.pop()
    if digest(data) != last["after"]:
        raise Refused("The file was changed elsewhere since, so it was not undone.")
    with open(f"{folder}/{last['copy']}", "rb") as file:
        replace(path, file.read())
    with open(folder + "/index.json", "w") as file:
        json.dump(entries, file)


def records(text, mark):
    """The file as [text as written, cells] pairs; an empty line has no cells."""
    lines = io.StringIO(text, newline="").readlines()
    used = []

    def feed():
        for line in lines:
            used.append(line)
            yield line

    found = []
    for row in csv.reader(feed(), delimiter=mark):
        found.append(["".join(used), row])
        used.clear()
    return found


def apply(path, change):
    if os.path.getsize(path) > BYTES:
        raise Refused("The file is too large to edit here.")
    with open(path, "rb") as file:
        data = file.read()
    if change["op"] == "undo":
        return undo(path, data)
    if workbook(path):
        if change["op"] != "set":
            raise Refused("Rows and columns of an Excel file are added in a spreadsheet program.")
        after = xlsx.change(data, change.get("sheet"), change["row"] + 2, change["column"] + 1, change["was"], change["value"])
        after, warning = xlsx.calculate(after)
        if after != data:
            replace(path, after)
            remember(path, data, after)
        return warning
    for encoding, mark in (("utf-16", (b"\xff\xfe", b"\xfe\xff")), ("utf-8-sig", b"\xef\xbb\xbf")):
        if data.startswith(mark):
            break
    else:
        encoding = "utf-8"
    try:
        text = data.decode(encoding)
    except UnicodeDecodeError:
        encoding = "cp1252"
        try:
            text = data.decode(encoding)
        except UnicodeDecodeError:
            raise Refused("The file's encoding is not understood, so it is not edited.") from None
    csv.field_size_limit(BYTES)
    mark = separator(text, path)
    newline = "\r\n" if "\r\n" in text else "\n"
    found = records(text, mark)
    table = [record for record in found if record[1]]  # the headings and rows, as shown
    width = max((len(record[1]) for record in table), default=0)

    def rewrite(record):
        written, row = record
        ending = written[len(written.rstrip("\r\n")):]
        quoting = csv.QUOTE_ALL if written.startswith('"') and written.rstrip("\r\n").endswith('"') \
            and written.count('"' + mark + '"') == len(row) - 1 else csv.QUOTE_MINIMAL
        out = io.StringIO()
        csv.writer(out, delimiter=mark, quoting=quoting, lineterminator="").writerow(row)
        record[0] = out.getvalue() + ending

    def at(number, most):
        if not isinstance(number, int) or not 0 <= number < most:
            raise Refused("The file changed meanwhile; nothing was saved.")
        return number

    op = change["op"]
    if op == "set":
        record = table[at(change["row"] + 1, len(table))]
        column = at(change["column"], width)
        row = record[1] + [""] * (column + 1 - len(record[1]))
        if shown(row[column]) != change["was"]:
            raise Refused("The file changed meanwhile; nothing was saved.")
        if row[column] != change["was"]:
            raise Refused("This cell has several lines or is very long; edit it in a text editor.")
        row[column] = " ".join(change["value"].splitlines())
        record[1] = row
        rewrite(record)
    elif op == "insert-row":
        after = table[at(change["row"] + 1, len(table))]
        if not after[0].endswith(("\n", "\r")):
            after[0] += newline
            fresh = ""
        else:
            fresh = newline
        record = [fresh, [""] * width]
        rewrite(record)
        found.insert(found.index(after) + 1, record)
    elif op == "delete-row":
        record = table[at(change["row"] + 1, len(table))]
        del found[found.index(record)]
    elif op in ("insert-column", "delete-column"):
        column = at(change["column"], width)
        if op == "delete-column" and width == 1:
            raise Refused("A table needs at least one column.")
        for record in table:
            record[1] = record[1] + [""] * (width - len(record[1]))
            if op == "insert-column":
                record[1].insert(column + 1, "")
            else:
                del record[1][column]
            rewrite(record)
    else:
        raise Refused("Unknown change.")
    try:
        after = "".join(record[0] for record in found).encode(encoding)
    except UnicodeEncodeError:
        raise Refused("The file's encoding cannot hold one of those characters.") from None
    if after != data:
        replace(path, after)
        remember(path, data, after)


def remote(path):
    return path.startswith("gsheet:")


def google(path, sheet, change=None):
    """What read() and edit() do, for a Google Sheet."""
    ident = path[len("gsheet:"):]
    if not re.fullmatch(r"[\w-]+", ident):
        return {"error": "That is not a Google Sheet."}
    try:
        if change:
            gsheet.change(ident, change, shown)
        name, rows, formulas, ticks, sheets, sheet, more, editable = gsheet.grid(ident, sheet, ROWS, COLUMNS)
    except gsheet.Refused as why:
        return {"error": str(why)}
    except Exception:  # an answer that is not what was expected
        return {"error": "Google's answer was not understood."}
    rows = [[shown(cell) for cell in row] for row in rows]
    return {**table(path, rows, more, "" if editable else "read only"), "book": True, "name": name, "sheets": sheets,
            "sheet": sheet, "formulas": formulas, "ticks": ticks, "undo": bool(gsheet.history(ident)[1])}


def edit(path, change):
    if remote(path):
        return google(path, change.get("sheet"), change)
    try:
        warning = apply(path, change)
    except Refused as why:
        return {"error": str(why)}
    except FileNotFoundError:
        return {"error": "The file is not there any more; nothing was saved."}
    except (OSError, csv.Error, KeyError, TypeError, ValueError, zipfile.BadZipFile):
        return {"error": "The change could not be saved."}
    reply = read(path, change.get("sheet"))
    if warning:
        reply["warning"] = warning
    return reply


def read(path, sheet=None):
    if remote(path):
        return google(path, sheet)
    try:
        if not stat.S_ISREG(os.stat(path).st_mode):
            return {"error": "That is not a file."}
        with open(path, "rb") as file:
            data = file.read(BYTES + 1)
    except FileNotFoundError:
        return {"error": "The file is not there any more."}
    except OSError:
        return {"error": "The file cannot be read."}
    more, data = len(data) > BYTES, data[:BYTES]
    if workbook(path):
        if more:
            return {"error": "The workbook is too large."}
        try:
            rows, formulas, ticks, sheets, sheet, more = xlsx.grid(data, sheet, ROWS, COLUMNS)
        except Refused as why:
            return {"error": str(why)}
        except Exception:  # a damaged workbook can fail in many ways
            return {"error": "The workbook could not be read."}
        extra = {"book": True, "sheets": sheets, "sheet": sheet, "formulas": formulas, "ticks": ticks}
        rows = [[shown(cell) for cell in row] for row in rows] or [[""]]
        return {**table(path, rows, more, ""), **extra}
    if data.startswith((b"\xff\xfe", b"\xfe\xff")):
        text = data.decode("utf-16", errors="replace")
    elif b"\0" in data:
        return {"error": "That is not a text table."}
    else:
        try:
            text = data.decode("utf-8-sig")
        except UnicodeDecodeError:
            text = data.decode("cp1252", errors="replace")
    csv.field_size_limit(BYTES)
    rows, cells = [], 0
    try:
        for row in csv.reader(io.StringIO(text, newline=""), delimiter=separator(text, path)):
            if not row:
                continue
            if len(rows) > ROWS or cells >= CELLS:
                more = True
                break
            more = more or len(row) > COLUMNS
            rows.append([shown(cell) for cell in row[:COLUMNS]])
            cells += len(rows[-1])
    except csv.Error:
        return {"error": "The file is not a well-formed table."}
    if not rows:
        return {"error": "The file is empty."}
    width = max(map(len, rows))
    for row in rows:
        row.extend([""] * (width - len(row)))
    return table(path, rows, more, "too large to edit" if len(data) >= BYTES else "")


def table(path, rows, more, locked):
    width = len(rows[0])
    head, body = rows[0], rows[1:]
    number = re.compile(r"\s*[-+]?[€$£]?\s?\d[\d ., ']*\s?[%€$£]?\s*$")
    chars, numeric = [], []
    for column in range(width):
        sample = [row[column] for row in body[:500]]
        chars.append(max([len(head[column])] + [len(value) for value in sample]))
        filled = [value for value in sample if value.strip()]
        numeric.append(bool(filled) and all(number.match(value) for value in filled))
    locked = locked or ("" if remote(path) or os.access(path, os.W_OK) else "read only")
    ticks = {f"{row},{column}": value == "TRUE" for row, line in enumerate(body)
             for column, value in enumerate(line) if value in ("TRUE", "FALSE")}
    return {"columns": head, "rows": body, "chars": chars, "numeric": numeric, "ticks": ticks, "more": more,
            "locked": locked, "undo": bool(history(path)[1])}


if __name__ == "__main__":
    if sys.argv[1:] in (["pick"], ["pick", "md"], ["pick", "json"]):
        print(json.dumps(pick(*sys.argv[2:])))
    elif len(sys.argv) in (3, 4) and sys.argv[1] == "read":
        print(json.dumps(read(*sys.argv[2:])))
    elif len(sys.argv) == 3 and sys.argv[1] == "edit":
        print(json.dumps(edit(sys.argv[2], json.loads(sys.stdin.readline()))))
    else:
        sys.exit(__doc__)
