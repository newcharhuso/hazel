#!/usr/bin/env python3
"""Steam's live downloads, and pause / resume / reorder / remove, through Steam's own debug port.

  steam.py status               -> {"ok": true, "overview": {...}, "items": [...]} or {"ok": false}
  steam.py do ACTION APPID      -> {"ok": true|false}      ACTION: pause resume up down

Needs Steam started with its remote debugging on (the file ~/.steam/steam/.cef-enable-remote-debugging, or the
-cef-enable-debugging option). The port is only ever opened on this machine: 127.0.0.1:8080, Steam's default.
Standard library only."""
import base64, http.client, json, os, socket, struct, sys

PORT = 8080
# Every call is evaluated in the page that holds Steam's client object; "0" is this computer, as in Steam's own pages.
ACTIONS = {"pause": "PauseAppUpdate", "resume": "ResumeAppUpdate", "up": "MoveAppUpdateUp", "down": "MoveAppUpdateDown"}


def page(port, wanted):
    conn = http.client.HTTPConnection("127.0.0.1", port, timeout=3)
    conn.request("GET", "/json")
    for item in json.loads(conn.getresponse().read()):
        if wanted(item):
            return item["webSocketDebuggerUrl"].split("/", 3)[3]
    raise OSError("no page")


def frames(sock):
    """Read one complete text message."""
    data, buf = b"", b""
    def need(n):
        nonlocal buf
        while len(buf) < n:
            chunk = sock.recv(65536)
            if not chunk:
                raise OSError("closed")
            buf += chunk
        out, buf = buf[:n], buf[n:]
        return out
    while True:
        first, second = need(2)
        size = second & 0x7F
        if size == 126:
            size = struct.unpack(">H", need(2))[0]
        elif size == 127:
            size = struct.unpack(">Q", need(8))[0]
        payload = need(size)
        if first & 0x0F == 8:
            raise OSError("closed")
        if first & 0x0F in (0, 1, 2):
            data += payload
            if first & 0x80:
                return data.decode()


def evaluate(expression, port=PORT, wanted=lambda item: item.get("title") == "SharedJSContext"):
    """Runs a script in the page of a program's debug port that `wanted` picks, and returns its value."""
    path = page(port, wanted)
    sock = socket.create_connection(("127.0.0.1", port), timeout=5)
    try:
        key = base64.b64encode(os.urandom(16)).decode()
        sock.sendall((f"GET /{path} HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                      f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n").encode())
        head = b""
        while b"\r\n\r\n" not in head:
            head += sock.recv(1)
        if b" 101 " not in head.split(b"\r\n")[0]:
            raise OSError("refused")
        body = json.dumps({"id": 1, "method": "Runtime.evaluate",
                           "params": {"expression": expression, "returnByValue": True, "awaitPromise": True}}).encode()
        mask = os.urandom(4)
        masked = bytes(b ^ mask[i % 4] for i, b in enumerate(body))
        n = len(body)
        header = bytes([0x81]) + (bytes([0x80 | n]) if n < 126 else bytes([0x80 | 126]) + struct.pack(">H", n) if n < 65536
                                  else bytes([0x80 | 127]) + struct.pack(">Q", n))
        sock.sendall(header + mask + masked)
        while True:
            reply = json.loads(frames(sock))
            if reply.get("id") == 1:
                result = reply.get("result", {})
                if "exceptionDetails" in result:
                    raise OSError("script failed")
                return result.get("result", {}).get("value")
    finally:
        sock.close()


STATUS = """(async () => {
  const seen = {}, stops = [];
  stops.push(SteamClient.Downloads.RegisterForDownloadOverview(o => { seen.overview = o; }));
  stops.push(SteamClient.Downloads.RegisterForDownloadItems((paused, list) => { seen.items = list; }));
  for (let i = 0; i < 20 && !(seen.overview && seen.items); i++) await new Promise(r => setTimeout(r, 50));
  for (const s of stops) { try { (s.unregister || s)(); } catch (e) {} }
  const o = seen.overview || {}, items = ((seen.items || [])[0] || {}).item_data || [];
  return JSON.stringify({ ok: true,
    overview: { appid: o.update_appid, state: o.update_state, speed: o.update_network_bytes_per_second,
                percent: o.overall_percent_complete,
                fetch: (o.progress || [])[2], stage: (o.progress || [])[3], eta: o.overall_estimated_time_remaining_sec, paused: o.paused },
    items: items.map(i => ({ appid: i.appid, active: i.active, paused: i.paused, completed: i.completed, queue: i.queue_index })) });
})()"""


def main():
    args = sys.argv[1:]
    try:
        if args[:1] == ["status"]:
            print(evaluate(STATUS))
        elif args[:1] == ["do"] and len(args) == 3 and args[1] in ACTIONS and args[2].isdigit():
            evaluate(f"(async () => {{ await SteamClient.Downloads.{ACTIONS[args[1]]}({int(args[2])}, '0'); return 'done'; }})()")
            print(json.dumps({"ok": True}))
        else:
            print(json.dumps({"ok": False}))
    except (OSError, ValueError, KeyError, IndexError, struct.error):
        print(json.dumps({"ok": False}))


if __name__ == "__main__":
    main()
