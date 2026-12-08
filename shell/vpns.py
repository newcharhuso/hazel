#!/usr/bin/env python3
"""The VPNs of this computer other than Mullvad, which the shell speaks to itself.

    vpns.py list       as JSON: {key, name, kind, state, detail}, state connected, connecting, disconnected or unknown
    vpns.py up KEY     connect; on failure the reason goes to standard error
    vpns.py down KEY   disconnect
    vpns.py setup KEY  what must be done once: for WARP, accept Cloudflare's terms (only when the user asks) and register
    vpns.py can-add    where NetworkManager is: {openconnect}, whether its sign-in kind can be made
    vpns.py add PROTOCOL SERVER   make an OpenConnect connection
    vpns.py import                pick a WireGuard or OpenVPN file and add it, switched off
    vpns.py remove KEY            delete a NetworkManager connection

    vpns.py login KEY             sign in to one and connect it, a question at a time

OpenConnect asks its own questions at every sign-in (group, name, password, one-time code). "login" prints each as
a JSON line {ask, options, secret, note} and reads the answer as a line on standard input; {status} says what it is
doing and {failed} why it gave up. Answers are passed on and kept nowhere.

Covered: the VPN and WireGuard connections of NetworkManager (so OpenVPN, WireGuard, OpenConnect and whatever else
it has a plugin for), Tailscale, Cloudflare WARP, NordVPN and Private Internet Access.
"""
import ctypes
import fcntl
import json
import os
import re
import select
import shutil
import signal
import subprocess
import sys
import tempfile
import termios

# Left once the user has accepted Cloudflare's terms here; only then is warp-cli told so.
ACCEPTED = (os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")) + "/hazel/warp-terms-accepted"
os.environ["PATH"] = os.path.expanduser("~/.local/bin") + ":" + os.environ.get("PATH", "/usr/bin")


def run(command, wait=6):
    """Exit status and what was said, in English so that it can be read."""
    try:
        done = subprocess.run(command, capture_output=True, text=True, errors="replace", timeout=wait,
                              stdin=subprocess.DEVNULL, env=dict(os.environ, LC_ALL="C.UTF-8"))
    except subprocess.TimeoutExpired:
        return 124, "", "No answer in time"
    except OSError as error:
        return 127, "", str(error)
    return done.returncode, done.stdout, done.stderr


def fields(line):
    """One line of nmcli -t: colons separate, and those inside a value are escaped."""
    return [re.sub(r"\\(.)", r"\1", part) for part in re.findall(r"(?:^|:)((?:\\.|[^\\:])*)", line)]


def openconnect(uuid):
    return run(["nmcli", "-g", "vpn.service-type", "connection", "show", "uuid", uuid])[1].strip().endswith(".openconnect")


def can_sign_in():
    return any(os.path.exists(folder + "/NetworkManager/VPN/nm-openconnect-service.name")
               for folder in ("/usr/lib", "/usr/lib64", "/usr/libexec", "/etc"))


def pick():
    """A file chosen by the user, "" if they thought better of it, None without a file picker."""
    if shutil.which("kdialog"):
        argv = ["kdialog", "--getopenfilename", os.path.expanduser("~"), "*.conf *.ovpn|WireGuard or OpenVPN files"]
    elif shutil.which("zenity"):
        argv = ["zenity", "--file-selection", "--file-filter=WireGuard or OpenVPN files | *.conf *.ovpn"]
    else:
        return None
    done = subprocess.run(argv, capture_output=True, text=True)
    return done.stdout.strip() if done.returncode == 0 else ""


def bring():
    path = pick()
    if path is None:
        return "Picking a file needs zenity or kdialog"
    if not path:
        return ""
    try:
        if os.path.getsize(path) > 1 << 20:
            return "That file is too large to be a VPN's"
        with open(path, encoding="utf-8", errors="replace") as file:
            text = file.read()
    except OSError:
        return "That file could not be read"
    if re.search(r"^\s*\[Interface\]", text, re.MULTILINE) and "PrivateKey" in text:
        # NetworkManager names the network device after the file, which allows 15 plain characters. The copy that
        # gets such a name holds the private key, so it lives only as long as the import, readable by no one else.
        name = re.sub(r"[^A-Za-z0-9_=+.-]", "-", os.path.splitext(os.path.basename(path))[0])[:15] or "wireguard"
        with tempfile.TemporaryDirectory(dir=os.environ.get("XDG_RUNTIME_DIR")) as folder:
            copy = os.path.join(folder, name + ".conf")
            with open(os.open(copy, os.O_WRONLY | os.O_CREAT, 0o600), "w", encoding="utf-8") as file:
                file.write(text)
            code, out, error = run(["nmcli", "connection", "import", "type", "wireguard", "file", copy], 45)
    elif re.search(r"^\s*(client\b|remote\s)", text, re.MULTILINE):
        # From where it is: such a file may name certificates beside it.
        code, out, error = run(["nmcli", "connection", "import", "type", "openvpn", "file", path], 45)
    else:
        return "That is not a WireGuard or OpenVPN file"
    if code != 0:
        return said(code, out, error)
    added = re.search(r"\(([0-9a-f-]{36})\)", out)
    if added:
        # An imported WireGuard connection starts by itself, and at every boot: adding one must not reroute anything.
        run(["nmcli", "connection", "modify", "uuid", added[1], "connection.autoconnect", "no"])
        run(["nmcli", "connection", "down", "uuid", added[1]], 20)
    return ""


def add(protocol, server):
    server = re.sub(r"^https://", "", server.strip()).rstrip("/")
    # No commas or spaces: the settings are handed over as one comma-separated list.
    if protocol not in ("anyconnect", "gp", "fortinet", "pulse") or not re.fullmatch(r"[A-Za-z0-9][\w.\-]*(:\d+)?(/[\w.\-/]*)?", server):
        return "That is not a server address"
    data = f"gateway={server},protocol={protocol},authtype=password,cookie-flags=2,gateway-flags=2,gwcert-flags=2,resolve-flags=2"
    return said(*run(["nmcli", "connection", "add", "type", "vpn", "vpn-type", "openconnect", "con-name", server,
                      "autoconnect", "no", "vpn.data", data], 45))


def remove(key):
    if key not in (v["key"] for v in network_manager()):
        return "Only VPN connections are removed here"
    return said(*run(["nmcli", "connection", "delete", "uuid", key[3:]], 45))


def say(**line):
    print(json.dumps(line), flush=True)


def notes(lines):
    """What the server has to say, without the talk about the connection itself."""
    text = re.sub(r"<br\s*/?>", "\n", "\n".join(lines), flags=re.IGNORECASE)
    quiet = re.compile(r"(POST|GET) |Connected to |SSL negotiation|XML POST|Attempting to |Got HTTP|Server certificate|\s*$")
    return "\n".join(line.strip() for line in text.splitlines() if not quiet.match(line.strip()))[-900:]


def question(prompt, said_before):
    options = []
    found = re.fullmatch(r"(.*?):?\s*\[(.+)\]\s*:?", prompt)
    if found:
        prompt, options = found[1], found[2].split("|")
    label = prompt.strip().rstrip(":").strip()
    if label.upper() == "GROUP":
        label = "Group"
    # Anything that is not plainly a name or a choice is hidden as it is typed.
    secret = not options and not re.search(r"user|login|name|'yes'", label, re.IGNORECASE)
    say(ask=label, options=options, secret=secret, note=notes(said_before))


def authenticate(command):
    """Run openconnect's sign-in, relaying its questions. Gives what it printed for the tunnel, or the reason."""
    master, slave = os.openpty()
    quiet = termios.tcgetattr(slave)
    quiet[3] &= ~termios.ECHO
    termios.tcsetattr(slave, termios.TCSANOW, quiet)

    def child():
        fcntl.ioctl(0, termios.TIOCSCTTY, 0)
        ctypes.CDLL(None).prctl(1, signal.SIGTERM)  # ends with this process, as when the sign-in is cancelled

    process = subprocess.Popen(command, stdin=slave, stderr=slave, stdout=subprocess.PIPE, start_new_session=True,
                               preexec_fn=child, env=dict(os.environ, LC_ALL="C.UTF-8"))
    os.close(slave)
    output = process.stdout.fileno()
    open_ends, texts = [master, output], {master: b"", output: b""}
    heard, found, answers, asking = [], {}, b"", False
    while open_ends:
        ready, _, _ = select.select(open_ends + [0], [], [], 0.4 if texts[master] else 90)
        if not ready:
            prompt = texts[master].decode(errors="replace").strip()
            if prompt.endswith((":", "?")):
                question(prompt, heard)
                heard, texts[master], asking = [], b"", True
            elif not prompt and not asking:
                process.kill()
                return None, "The server did not answer"
            continue
        for end in ready:
            try:
                data = os.read(end, 4096)
            except OSError:
                data = b""
            if end == 0:
                if not data:
                    process.kill()
                    return None, "Cancelled"
                answers += data
                if asking and b"\n" in answers:
                    answer, answers = answers.split(b"\n", 1)
                    os.write(master, answer + b"\n")
                    asking = False
                    say(status="Signing in…")
                continue
            if not data:
                open_ends.remove(end)
                continue
            *lines, texts[end] = (texts[end] + data).split(b"\n")
            for line in (raw.decode(errors="replace").rstrip("\r") for raw in lines):
                value = re.fullmatch(r"(COOKIE|HOST|CONNECT_URL|FINGERPRINT|RESOLVE)='(.*)'", line)
                if value and end == output:
                    found[value[1]] = value[2]
                else:
                    heard.append(line)
    os.close(master)
    if process.wait() == 0 and "COOKIE" in found:
        return found, ""
    return None, notes(heard)[-240:] or "The sign-in failed"


def login(key):
    uuid = key[3:]
    data = run(["nmcli", "-g", "vpn.data", "connection", "show", "uuid", uuid])[1].replace("\\", "")
    settings = dict(re.findall(r"([\w-]+)\s*=\s*([^,\n]*)", data))
    gateway = settings.get("gateway", "").strip()
    if not key.startswith("nm:") or not gateway or gateway.startswith("-"):
        return "That connection has no server address"
    if not shutil.which("openconnect"):
        return "The openconnect program is not installed"
    say(status="Contacting the server…")
    found, problem = authenticate(["openconnect", "--authenticate", "--protocol=" + (settings.get("protocol", "").strip() or "anyconnect"), gateway])
    if problem:
        return problem
    say(status="Connecting…")
    secrets = {"cookie": found["COOKIE"], "gateway": found.get("CONNECT_URL") or found.get("HOST", ""),
               "gwcert": found.get("FINGERPRINT", ""), "resolve": found.get("RESOLVE", "")}
    lines = "".join(f"vpn.secrets.{name}:{value}\n" for name, value in secrets.items() if value)
    # Through a pipe: the session cookie is as good as the password, so it goes neither on disk nor on a command line.
    # NetworkManager has once asked for the cookie before nmcli was listening; the cookie is still good then.
    for attempt in (1, 2):
        try:
            done = subprocess.run(["nmcli", "--wait", "40", "connection", "up", "uuid", uuid, "passwd-file", "/dev/stdin"],
                                  input=lines, capture_output=True, text=True, timeout=50)
        except subprocess.TimeoutExpired:
            return "No answer in time"
        problem = said(done.returncode, done.stdout, done.stderr)
        if "ecrets" not in problem and "agent" not in problem:
            break
    return problem


def network_manager():
    if not shutil.which("nmcli"):
        return []
    # A tunnel made by another program (Mullvad, Tailscale, wg-quick) shows up too, but is not NetworkManager's.
    code, out, _ = run(["nmcli", "-t", "-f", "DEVICE,STATE", "device"])
    foreign = {f[0] for f in map(fields, out.splitlines()) if len(f) > 1 and "externally" in f[1]}
    code, out, _ = run(["nmcli", "-t", "-f", "UUID,TYPE,STATE,DEVICE,NAME", "connection", "show"])
    found = []
    for line in out.splitlines() if code == 0 else []:
        parts = fields(line)
        if len(parts) != 5 or parts[1] not in ("vpn", "wireguard") or parts[3] in foreign:
            continue
        uuid, kind, state, _, name = parts
        label = "WireGuard" if kind == "wireguard" else "OpenConnect" if openconnect(uuid) else "NetworkManager"
        found.append({"key": "nm:" + uuid, "name": name, "kind": label,
                      "state": {"activated": "connected", "activating": "connecting", "deactivating": "connecting"}.get(state, "disconnected"),
                      "detail": ""})
    return found


def tailscale_state(code, out):
    try:
        state = json.loads(out)["BackendState"]
    except (ValueError, KeyError, TypeError):
        return "unknown", "The service is not answering"
    if state == "NeedsLogin":
        return "disconnected", "Not signed in"
    return {"Running": "connected", "Starting": "connecting"}.get(state, "disconnected"), ""


def worded(pattern):
    def read(code, out):
        if "Terms of Service" in out:
            return "setup", "Cloudflare's terms are not accepted yet"
        if "Registration Missing" in out:
            return "setup", "This computer is not registered yet"
        found = re.search(pattern, out, re.MULTILINE)
        if not found:
            return "unknown", "The service is not answering"
        word = found[1].lower()
        if word == "connected":
            return "connected", ""
        return ("connecting" if word.endswith("ing") else "disconnected"), ""
    return read


# key: name, program, how to ask, how to read the answer, connect, disconnect
PROGRAMS = {
    "tailscale": ("Tailscale", "tailscale", ["status", "--json"], tailscale_state, ["up"], ["down"]),
    "warp": ("Cloudflare WARP", "warp-cli", ["status"], worded(r"Status(?: update)?:\s*(\w+)"), ["connect"], ["disconnect"]),
    "nordvpn": ("NordVPN", "nordvpn", ["status"], worded(r"Status:\s*(\w+)"), ["connect"], ["disconnect"]),
    "pia": ("Private Internet Access", "piactl", ["get", "connectionstate"], worded(r"^(\w+)\s*$"), ["connect"], ["disconnect"]),
}


def command(program, words):
    return [program] + (["--accept-tos"] if program == "warp-cli" and os.path.exists(ACCEPTED) else []) + words


def listed():
    found = []
    for key, (name, program, ask, read, _, _) in PROGRAMS.items():
        if shutil.which(program):
            code, out, error = run(command(program, ask))
            state, detail = read(code, out + error)
            found.append({"key": key, "name": name, "kind": "", "state": state, "detail": detail})
    return found + network_manager()


def said(code, out, error):
    """Why a command failed, or nothing."""
    if code == 0:
        return ""
    return " ".join((error.strip() or out.strip()).split())[:240] or "That was refused"


def setup(key):
    if key != "warp":
        return "There is nothing to set up"
    os.makedirs(os.path.dirname(ACCEPTED), exist_ok=True)
    open(ACCEPTED, "a").close()
    code, out, error = run(command("warp-cli", ["status"]))
    if "Registration Missing" in out + error:
        return said(*run(command("warp-cli", ["registration", "new"]), 45))
    return said(code, out, error)


def switch(key, up):
    if up and key.startswith("nm:") and openconnect(key[3:]):
        return "This one asks for a sign-in: use its row in the network menu"
    if key.startswith("nm:"):
        line = ["nmcli", "--wait", "40", "connection", "up" if up else "down", "uuid", key[3:]]
    elif key in PROGRAMS:
        _, program, _, _, connect, disconnect = PROGRAMS[key]
        line = command(program, connect if up else disconnect)
    else:
        return "There is no such VPN"
    problem = said(*run(line, 45))
    if "ecrets were required" in problem:
        return "It needs a password that is not saved. Save it in the connection's settings first."
    return problem


if __name__ == "__main__":
    if sys.argv[1:] == ["list"]:
        print(json.dumps(listed()))
    elif sys.argv[1:] == ["can-add"]:
        if not shutil.which("nmcli"):
            sys.exit(1)
        say(openconnect=can_sign_in())
    elif sys.argv[1:] == ["import"]:
        problem = bring()
        if problem:
            sys.exit(problem)
    elif len(sys.argv) == 4 and sys.argv[1] == "add":
        problem = add(sys.argv[2], sys.argv[3])
        if problem:
            sys.exit(problem)
    elif len(sys.argv) == 3 and sys.argv[1] == "login":
        problem = login(sys.argv[2])
        if problem:
            say(failed=problem)
            sys.exit(1)
    elif len(sys.argv) == 3 and sys.argv[1] == "remove":
        problem = remove(sys.argv[2])
        if problem:
            sys.exit(problem)
    elif len(sys.argv) == 3 and sys.argv[1] in ("up", "down", "setup"):
        problem = setup(sys.argv[2]) if sys.argv[1] == "setup" else switch(sys.argv[2], sys.argv[1] == "up")
        if problem:
            sys.exit(problem)
    else:
        sys.exit(__doc__)
