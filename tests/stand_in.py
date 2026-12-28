#!/usr/bin/env python3
"""A stand-in for bookci.app for the tests: a few pages that behave like the real ones, nothing else.
Used on the Mac that runs the simulator:  python3 tests/stand_in.py 8099"""
import json
import subprocess
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(sys.argv[1])
SEEN = []   # what the app sent to /api/device-token/register

STYLE = """<style>body{margin:0;font:17px -apple-system;background:%s;color:%s}
.top{position:sticky;top:0;padding:12px;display:flex;gap:12px;align-items:center;background:inherit;border-bottom:1px solid #8886}
main{padding:12px;display:grid;gap:14px}a,button{font:inherit;padding:12px;border:1px solid #8886;border-radius:10px;color:inherit;background:none;text-align:left}</style>"""


def page(title, body, dark=True, script=""):
    look = STYLE % (("#080a12", "#f4f3ee") if dark else ("#f7f7fb", "#14161f"))
    return (f'<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>{title}</title>'
            f'<meta name="viewport" content="width=device-width,initial-scale=1">{look}</head><body>'
            f'<div class="top"><b>BookCi</b><button id="out">Log out</button></div><main><h1>{title}</h1>{body}</main>'
            "<script>document.getElementById('out').onclick=function(){location.href='https://localhost/index.html?logout=1'};"
            f"{script}</script></body></html>").encode()


def small_pdf():
    objects = [b"<</Type/Catalog/Pages 2 0 R>>", b"<</Type/Pages/Kids[3 0 R]/Count 1>>",
               b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 200]/Contents 4 0 R/Resources<</Font<</F 5 0 R>>>>>>"]
    text = b"BT /F 24 Tf 40 100 Td (QR sheet to print) Tj ET"
    objects += [b"<</Length %d>>stream\n%s\nendstream" % (len(text), text), b"<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>"]
    out, places = b"%PDF-1.4\n", []
    for number, content in enumerate(objects, 1):
        places.append(len(out))
        out += b"%d 0 obj%s\nendobj\n" % (number, content)
    start = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objects) + 1)
    out += b"".join(b"%010d 00000 n \n" % p for p in places)
    return out + b"trailer<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % (len(objects) + 1, start)


ASK_FOR_ALERTS = """
var PN=window.Capacitor&&window.Capacitor.Plugins.PushNotifications;
if(PN){PN.checkPermissions().then(function(r){return r.receive==='prompt'?PN.requestPermissions():r;})
.then(function(r){document.getElementById('alerts').textContent='Alerts: '+r.receive;});
PN.addListener('pushNotificationReceived',function(){document.getElementById('got').textContent='Alert received';});
PN.addListener('pushNotificationActionPerformed',function(n){document.getElementById('got').textContent='Alert opened: '+n.notification.data.type;});}
"""


class Pages(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def answer(self, body, kind="text/html; charset=utf-8", status=200, extra=()):
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        for name, value in extra:
            self.send_header(name, value)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def do_HEAD(self):
        self.do_GET()

    def do_OPTIONS(self):
        self.answer(b"")

    def do_POST(self):
        got = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
        SEEN.append(dict(got, path=self.path))
        self.answer(json.dumps({"ok": True, "name": "Example Barbershop"}).encode(), "application/json")

    def do_GET(self):
        path = self.path.split("?")[0]
        unlocked = "unlocked=1" in self.headers.get("Cookie", "")
        if path == "/seen":
            self.answer(json.dumps(SEEN).encode(), "application/json")
        elif path == "/push":
            note = {"aps": {"alert": {"title": "New booking — Example Barbershop",
                                      "body": "Example Client · Haircut · Wednesday, 30 December · 17:30"},
                            "sound": "default", "badge": 1, "thread-id": "shop-1", "interruption-level": "time-sensitive"},
                    "type": "new_booking", "shop_id": "1"}
            done = subprocess.run(["xcrun", "simctl", "push", "booted", "app.bookci.mobile", "-"], input=json.dumps(note).encode(),
                                  capture_output=True)
            self.answer(done.stdout + done.stderr, "text/plain")
        elif path == "/client/login":
            self.answer(page("Client login", f'<p id="agent">Agent: {self.headers.get("User-Agent")}</p>'
                             f'<p>Asked for: {self.headers.get("Accept-Language")}</p><p id="lang"></p>'
                             '<a href="tel:+34600000000">Call</a>', dark=False,
                             script="document.getElementById('lang').textContent='Language: '+navigator.language;"))
        elif path.startswith("/b/"):
            self.answer(page("Example business page", "<p>Services</p>", dark=False))
        elif path.endswith("/qr.pdf"):
            if unlocked:
                self.answer(small_pdf(), "application/pdf", extra=[("Content-Disposition", 'inline; filename="bookci-qr-example.pdf"')])
            else:
                self.answer(page("Password needed", ""), status=401)
        elif "/receipt" in path:
            self.answer(page("Receipt R-2026-000001" if unlocked else "Password needed",
                             f'<p>Haircut</p><button onclick="window.print()">Print</button>'
                             f'<a href="{path}" target="_blank">Open in the browser</a>', dark=False))
        elif path.startswith(("/staff/", "/owner/")):
            who = "Staff" if path.startswith("/staff/") else "Owner"
            self.answer(page(f"{who} dashboard", '<p id="alerts">Alerts: ?</p><p id="got"></p>'
                             f'<a href="{path}/receipt/1" target="_blank">Receipt</a>'
                             f'<form action="{path}/qr.pdf" target="_blank"><input type="hidden" name="who" value="store">'
                             '<button>QR sheet</button></form>'
                             '<a href="/b/example" target="_blank">Preview my business</a>'
                             '<a href="/slow">Slow page</a><a href="http://127.0.0.1:1/">Server that is down</a>'
                             '<div style="height:900px"></div><p>End of the page</p>', script=ASK_FOR_ALERTS),
                        extra=[("Set-Cookie", "unlocked=1; Path=/; HttpOnly; SameSite=Lax; Max-Age=3600")])
        elif path == "/slow":
            time.sleep(6)
            self.answer(page("Slow page", ""))
        else:
            self.answer(b"ok", "text/plain")


ThreadingHTTPServer(("127.0.0.1", PORT), Pages).serve_forever()
