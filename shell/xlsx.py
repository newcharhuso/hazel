"""Excel files for the table widget (see table.py), read and changed with the standard library.

Reading shows the results the file holds. A change rewrites the one cell in the sheet's XML, leaving everything
else as it was. Python cannot work formulas out, so where there are any, LibreOffice calculates a temporary copy
and only the results are put back into the file: it never writes the file itself.
"""
import contextlib
import datetime
import fcntl
import html
import io
import os
import posixpath
import re
import shutil
import signal
import subprocess
import tempfile
import zipfile
from xml.etree import ElementTree

UNPACKED = 200 << 20
MAIN = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
RELATION = "{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id"
# One cell element; they do not nest.
CELL = re.compile(r"<((?:\w+:)?)c(?=[\s/>])([^>]*?)(?:/>|>(.*?)</\1c>)", re.DOTALL)
ROW = re.compile(r"<((?:\w+:)?)row(?=[\s/>])([^>]*?)(?:/>|>(.*?)</\1row>)", re.DOTALL)
ATTRIBUTE = re.compile(r'([\w:]+)="([^"]*)"')


class Refused(Exception):
    pass


def number_of(letters):
    value = 0
    for letter in letters:
        value = value * 26 + ord(letter) - 64
    return value


def letters_of(number):
    text = ""
    while number:
        number, rest = divmod(number - 1, 26)
        text = chr(65 + rest) + text
    return text


def where(reference):
    found = re.match(r"([A-Z]+)(\d+)$", reference)
    return int(found[2]), number_of(found[1])


class Book:
    def __init__(self, data):
        try:
            self.zip = zipfile.ZipFile(io.BytesIO(data))
            if sum(item.file_size for item in self.zip.infolist()) > UNPACKED:
                raise Refused("The workbook is too large.")
            workbook = self.xml("xl/workbook.xml")
            targets = {item.get("Id"): item.get("Target") for item in self.xml("xl/_rels/workbook.xml.rels")}
        except (zipfile.BadZipFile, KeyError, ElementTree.ParseError):
            raise Refused("That is not an Excel workbook.") from None
        self.sheets = []  # (name, part in the zip)
        for sheet in workbook.iter(MAIN + "sheet"):
            target = targets.get(sheet.get(RELATION), "")
            part = target.lstrip("/") if target.startswith("/") else posixpath.normpath("xl/" + target)
            if "worksheets/" in part and sheet.get("state") not in ("hidden", "veryHidden"):
                self.sheets.append((sheet.get("name"), part))
        if not self.sheets:
            raise Refused("The workbook has no sheets to show.")
        properties = workbook.find(MAIN + "workbookPr")
        self.since = datetime.datetime(1904, 1, 1) if properties is not None and properties.get("date1904") in ("1", "true") \
            else datetime.datetime(1899, 12, 30)
        self.strings = []
        if "xl/sharedStrings.xml" in self.zip.namelist():
            for item in self.xml("xl/sharedStrings.xml").findall(MAIN + "si"):
                # Plain text, or runs of formatted text; the phonetic guides are left out.
                parts = item.findall(MAIN + "t") + item.findall(f"{MAIN}r/{MAIN}t")
                self.strings.append("".join(part.text or "" for part in parts))
        self.formats = []  # number format code of each cell style
        if "xl/styles.xml" in self.zip.namelist():
            styles = self.xml("xl/styles.xml")
            codes = {9: "0%", 10: "0.00%", 14: "yyyy-mm-dd", 15: "yyyy-mm-dd", 16: "yyyy-mm-dd", 17: "yyyy-mm-dd",
                     18: "h:mm", 19: "h:mm", 20: "h:mm", 21: "h:mm", 22: "yyyy-mm-dd h:mm", 45: "h:mm", 46: "h:mm",
                     47: "h:mm", 2: "0.00", 4: "0.00", 1: "0", 3: "0"}
            for item in styles.iter(MAIN + "numFmt"):
                codes[int(item.get("numFmtId"))] = item.get("formatCode", "")
            holder = styles.find(MAIN + "cellXfs")
            for style in holder if holder is not None else []:
                self.formats.append(codes.get(int(style.get("numFmtId", 0)), ""))

    def xml(self, part):
        return ElementTree.fromstring(self.zip.read(part))

    def part(self, name):
        return next((part for sheet, part in self.sheets if sheet == name), self.sheets[0][1])

    def cells(self, part):
        """{(row, column): {"type", "style", "value", "formula", "shared"}} of one sheet."""
        found, row = {}, 0
        for line in self.xml(part).iter(MAIN + "row"):
            row = int(line.get("r", row + 1))
            column = 0
            for cell in line.findall(MAIN + "c"):
                column = where(cell.get("r"))[1] if cell.get("r") else column + 1
                formula = cell.find(MAIN + "f")
                value = cell.findtext(MAIN + "v")
                kind = cell.get("t", "n")
                if kind == "inlineStr":
                    value = "".join(t.text or "" for t in cell.iter(MAIN + "t"))
                elif kind == "s" and value is not None:
                    value = self.strings[int(value)]
                found[row, column] = {
                    "type": kind, "style": int(cell.get("s", 0)), "value": value,
                    "formula": None if formula is None else "=" + (formula.text or "…"),
                    "shared": formula is not None and formula.get("t") in ("shared", "array", "dataTable"),
                }
        return found

    def code(self, style):
        return self.formats[style] if 0 <= style < len(self.formats) else ""

    def shown(self, cell):
        value = cell["value"]
        if value is None:
            return ""
        if cell["type"] == "b":
            return "TRUE" if value in ("1", "true") else "FALSE"
        if cell["type"] != "n":
            return value
        try:
            number = float(value)
        except ValueError:
            return value
        code = self.code(cell["style"]).split(";")[0]
        bare = re.sub(r'"[^"]*"|\[[^\]]*\]|\\.', "", code)
        if re.search("[ydhs]", bare, re.I):
            try:
                moment = self.since + datetime.timedelta(days=number)
            except OverflowError:
                return value
            if number < 1:
                return moment.strftime("%H:%M")
            return moment.strftime("%Y-%m-%d %H:%M" if re.search("h", bare, re.I) else "%Y-%m-%d")
        decimals = re.search(r"\.([0#]+)", bare)
        places = len(decimals[1]) if decimals else None
        if "%" in bare:
            return f"{number * 100:.{places or 0}f}%"
        if places is not None or bare in ("0", "#,##0"):
            return f"{number:.{places or 0}f}"
        return str(int(number)) if number.is_integer() and abs(number) < 1e15 else f"{number:.10g}"


def grid(data, name, rows_limit, columns_limit):
    """(rows of display text, {"row,column": formula} and {"row,column": true|false} for the boolean cells, both by
    position in the rows below the headings, sheet names, shown sheet, cut)."""
    book = Book(data)
    part = book.part(name)
    cells = book.cells(part)
    # Files written by scripts may hold formulas without any results; those are worked out for showing only.
    # (An empty result of text is marked as text; an empty one that is not was never worked out.)
    if any(cell["formula"] and not cell["value"] and cell["type"] != "str" for cell in cells.values()):
        book = Book(calculate(data)[0])
        cells = book.cells(part)
    # Styled but empty cells often reach far beyond what is written.
    used = [place for place, cell in cells.items() if cell["value"] not in (None, "") or cell["formula"]]
    last_row = max((row for row, _ in used), default=0)
    last_column = max((column for _, column in used), default=0)
    more = last_row > rows_limit + 1 or last_column > columns_limit
    rows, formulas, ticks = [], {}, {}
    for row in range(1, min(last_row, rows_limit + 1) + 1):
        line = []
        for column in range(1, min(last_column, columns_limit) + 1):
            cell = cells.get((row, column))
            line.append(book.shown(cell) if cell else "")
            if cell and cell["formula"]:
                formulas[f"{row - 2},{column - 1}"] = cell["formula"]
            if cell and cell["type"] == "b" and cell["value"] is not None:
                ticks[f"{row - 2},{column - 1}"] = cell["value"] in ("1", "true")
        rows.append(line)
    names = [sheet for sheet, _ in book.sheets]
    return rows, formulas, ticks, names, next(sheet for sheet, found in book.sheets if found == part), more


# ---- changing

def attributes(text):
    return dict(ATTRIBUTE.findall(text))


def element(prefix, name, found, inside=None):
    head = f"<{prefix}{name}" + "".join(f' {key}="{value}"' for key, value in found.items())
    return head + "/>" if inside is None else f"{head}>{inside}</{prefix}{name}>"


def escape(text):
    return html.escape(re.sub(r"[\x00-\x08\x0b\x0c\x0e-\x1f]", "", text), quote=False)


def contents(book, value, style, prefix):
    """The attributes and inside of a cell holding what was typed."""
    tag = lambda name, text, extra="": f"<{prefix}{name}{extra}>{text}</{prefix}{name}>"
    if value == "":
        return {}, None
    if value.startswith("=") and len(value) > 1:
        return {}, tag("f", escape(value[1:]))
    if value.upper() in ("TRUE", "FALSE"):
        return {"t": "b"}, tag("v", "1" if value.upper() == "TRUE" else "0")
    code = book.code(style)
    plain = value.strip()
    if re.fullmatch(r"-?(0|[1-9]\d*)(\.\d+)?%", plain):
        return {}, tag("v", repr(float(plain[:-1]) / 100))
    if re.fullmatch(r"-?(0|[1-9]\d{0,14})(\.\d+)?", plain):
        number = float(plain) / 100 if "%" in code else float(plain)
        return {}, tag("v", str(int(number)) if number.is_integer() else repr(number))
    if re.fullmatch(r"\d{4}-\d\d-\d\d", plain) and re.search("[yd]", code, re.I):
        with contextlib.suppress(ValueError):
            return {}, tag("v", str((datetime.datetime.fromisoformat(plain) - book.since).days))
    return {"t": "inlineStr"}, tag("is", tag("t", escape(value), ' xml:space="preserve"'))


def put(text, row, column, make):
    """The sheet's XML with the cell at (row, column) replaced by make(prefix, its attributes)."""
    reference = letters_of(column) + str(row)
    for line in ROW.finditer(text):
        if int(attributes(line[2]).get("r", 0)) != row:
            continue
        prefix, inside = line[1], line[3] or ""
        place = len(inside)
        for cell in CELL.finditer(inside):
            found = attributes(cell[2]).get("r", "")
            if found == reference:
                new = make(prefix, attributes(cell[2]))
                inside = inside[:cell.start()] + new + inside[cell.end():]
                break
            if found and where(found)[1] > column:
                place = cell.start()
                inside = inside[:place] + make(prefix, {"r": reference}) + inside[place:]
                break
        else:
            inside += make(prefix, {"r": reference})
        head = attributes(line[2])
        head.pop("spans", None)  # only a hint, and now perhaps wrong
        return text[:line.start()] + element(prefix, "row", head, inside) + text[line.end():]
    raise Refused("The file changed meanwhile; nothing was saved.")


def repack(book, changed, dropped=()):
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w") as new:
        for item in book.zip.infolist():
            if item.filename in dropped:
                continue
            data = changed.get(item.filename)
            # A fresh header: writing with the old one would alter the source's own index.
            header = zipfile.ZipInfo(item.filename, item.date_time)
            header.external_attr = item.external_attr
            new.writestr(header, book.zip.read(item) if data is None else data, compress_type=zipfile.ZIP_DEFLATED)
    return out.getvalue()


def change(data, name, row, column, was, value):
    """The workbook with one cell changed; row and column count from 1."""
    book = Book(data)
    part = book.part(name)
    cell = book.cells(part).get((row, column))
    now = "" if not cell else cell["formula"] or book.shown(cell)
    if " ".join(now[:500].splitlines()) != was:
        raise Refused("The file changed meanwhile; nothing was saved.")
    if now != was:
        raise Refused("This cell has several lines or is very long; edit it in a spreadsheet program.")
    if cell and cell["shared"]:
        raise Refused("This formula is shared with other cells; edit it in a spreadsheet program.")
    value = " ".join(value.splitlines())
    style = cell["style"] if cell else 0

    def make(prefix, old):
        head = {key: old[key] for key in ("r", "s") if key in old}
        extra, inside = contents(book, value, style, prefix)
        return element(prefix, "c", {**head, **extra}, inside)

    changed = {part: put(book.zip.read(part).decode(), row, column, make).encode()}
    dropped = ()
    # The list of formula cells would no longer match; spreadsheet programs build it again.
    if (value.startswith("=") or (cell and cell["formula"])) and "xl/calcChain.xml" in book.zip.namelist():
        dropped = ("xl/calcChain.xml",)
        for listing, pattern in (("[Content_Types].xml", r'<Override[^>]*calcChain\.xml"[^>]*/>'),
                                 ("xl/_rels/workbook.xml.rels", r'<Relationship[^>]*calcChain\.xml"[^>]*/>')):
            changed[listing] = re.sub(pattern, "", book.zip.read(listing).decode()).encode()
    return repack(book, changed, dropped)


# ---- formulas

SETTINGS = """<?xml version="1.0" encoding="UTF-8"?>
<oor:items xmlns:oor="http://openoffice.org/2001/registry" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<item oor:path="/org.openoffice.Office.Calc/Formula/Load"><prop oor:name="OOXMLRecalcMode" oor:op="fuse"><value>0</value></prop></item>
<item oor:path="/org.openoffice.Office.Calc/Content/Update"><prop oor:name="Link" oor:op="fuse"><value>1</value></prop></item>
<item oor:path="/org.openoffice.Office.Common/Security/Scripting"><prop oor:name="MacroSecurityLevel" oor:op="fuse"><value>3</value></prop></item>
<item oor:path="/org.openoffice.Office.Common/Security/Scripting"><prop oor:name="DisableMacrosExecution" oor:op="fuse"><value>true</value></prop></item>
<item oor:path="/org.openoffice.Office.Common/Misc"><prop oor:name="UseOpenCL" oor:op="fuse"><value>false</value></prop></item>
<item oor:path="/org.openoffice.Office.Common/VCL"><prop oor:name="UseSkia" oor:op="fuse"><value>false</value></prop></item>
</oor:items>
"""

# LibreOffice looks for a graphics card when it starts, which wakes a sleeping one and takes seconds; there is
# nothing to draw here.
NO_GPU = {
    "SAL_USE_VCLPLUGIN": "svp", "SAL_DISABLEGL": "1", "SAL_DISABLE_OPENCL": "1", "SAL_SKIA": "raster",
    "OCL_ICD_VENDORS": "/nonexistent", "VK_DRIVER_FILES": "/nonexistent", "VK_ICD_FILENAMES": "/nonexistent",
    "__EGL_VENDOR_LIBRARY_FILENAMES": "/nonexistent", "__GLX_VENDOR_LIBRARY_NAME": "mesa", "CUDA_VISIBLE_DEVICES": "",
}


def sheet_formulas(book, part):
    return [place for place, cell in book.cells(part).items() if cell["formula"]]


def office(source, folder):
    """LibreOffice's own copy of `source`, calculated; with its own settings and no network."""
    program = shutil.which("soffice") or shutil.which("libreoffice")
    if not program:
        raise Refused("LibreOffice is not installed")
    cache = (os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")) + "/hazel/office"
    os.makedirs(cache + "/user", mode=0o700, exist_ok=True)
    with open(cache + "/lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)  # one at a time can use the settings folder
        with open(cache + "/user/registrymodifications.xcu", "w") as settings:
            settings.write(SETTINGS)
        argv = [program, f"-env:UserInstallation=file://{cache}", "--headless", "--norestore", "--convert-to", "xlsx",
                "--outdir", folder + "/out", source]
        # A formula must not be able to send the sheet anywhere.
        alone = ["unshare", "--user", "--map-current-user", "--net"]
        if shutil.which("unshare") and subprocess.run(alone + ["true"], capture_output=True).returncode == 0:
            argv = alone + argv
        process = subprocess.Popen(argv, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True,
                                   env=dict(os.environ, **NO_GPU))
        try:
            process.wait(timeout=60)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            raise Refused("LibreOffice took too long") from None
    made = folder + "/out/" + os.path.splitext(os.path.basename(source))[0] + ".xlsx"
    if not os.path.exists(made):
        raise Refused("LibreOffice could not calculate it")
    with open(made, "rb") as file:
        return file.read()


def calculate(data):
    """(the workbook with its formulas' results brought up to date, why that was not possible or "")."""
    book = Book(data)
    parts = {name: (part, sheet_formulas(book, part)) for name, part in book.sheets}
    if not any(formulas for _, formulas in parts.values()):
        return data, ""

    def without_results(text):
        def strip(cell):
            inside = cell[3]
            if inside is None or not re.search(r"<(?:\w+:)?f[\s/>]", inside):
                return cell[0]
            head = attributes(cell[2])
            head.pop("t", None)
            return element(cell[1], "c", head, re.sub(r"<((?:\w+:)?)v>.*?</\1v>", "", inside, flags=re.DOTALL))
        return CELL.sub(strip, text)

    try:
        with tempfile.TemporaryDirectory(dir=os.environ.get("XDG_RUNTIME_DIR")) as folder:
            with open(folder + "/table.xlsx", "wb") as file:
                file.write(repack(book, {part: without_results(book.zip.read(part).decode()).encode()
                                         for part, formulas in parts.values() if formulas}))
            solved = Book(office(folder + "/table.xlsx", folder))
        changed, unknown = {}, []
        for name, (part, formulas) in parts.items():
            if not formulas:
                continue
            results = solved.cells(solved.part(name))

            def fill(cell, results=results):
                inside = cell[3]
                head = attributes(cell[2])
                formula = inside and re.search(r"<((?:\w+:)?)f(?:\s[^>]*)?(?:/>|>.*?</\1f>)", inside, re.DOTALL)
                if not formula or "r" not in head:
                    return cell[0]
                result = results.get(where(head["r"]))
                if not result or result["value"] is None:
                    return cell[0]
                # A function LibreOffice does not know: the result already there is better than its error.
                if result["value"] == "#NAME?" and re.search(r"<(?:\w+:)?v>(?!#)", inside):
                    unknown.append(head["r"])
                    return cell[0]
                head.pop("t", None)
                kind = {"b": "b", "e": "e", "s": "str", "str": "str", "inlineStr": "str"}.get(result["type"])
                if kind:
                    head["t"] = kind
                prefix = cell[1]
                return element(prefix, "c", head, f"{formula[0]}<{prefix}v>{escape(result['value'])}</{prefix}v>")

            changed[part] = CELL.sub(fill, book.zip.read(part).decode()).encode()
        return repack(book, changed), "Saved, but LibreOffice does not know some formulas, which keep their old results." if unknown else ""
    except (Refused, OSError, zipfile.BadZipFile) as why:
        return data, f"Saved, but formulas were not recalculated: {why if isinstance(why, Refused) else 'something went wrong'}."
