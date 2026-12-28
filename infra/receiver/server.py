import json
import os
import uuid
from datetime import datetime
from html import escape
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs
from urllib.request import Request, urlopen

# Inside a container, "localhost" is the container itself.
# This name reaches the Logic App on your computer instead.
HOST = os.environ.get("LOGIC_APP_HOST", "host.docker.internal")

approvals = {}

PAGE = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width">
<title>Approvals</title>
<style>
  body {{ font-family: Segoe UI, sans-serif; max-width: 760px; margin: 40px auto; padding: 0 16px; color: #1f2937; }}
  table {{ width: 100%; border-collapse: collapse; }}
  th, td {{ text-align: left; padding: 12px 8px; border-bottom: 1px solid #d1d5db; }}
  button {{ font-size: 15px; padding: 8px 16px; border: 0; border-radius: 6px; color: #fff; cursor: pointer; }}
  .approve {{ background: #15803d; }}
  .reject {{ background: #b91c1c; }}
</style>
</head>
<body>
<h1>Invoices to approve</h1>
<table>
<tr><th>Invoice</th><th>Received</th><th>Decision</th></tr>
{rows}
</table>
<p><a href="/">Refresh</a></p>
</body>
</html>"""

BUTTONS = """<form method="post" action="/decide">
<input type="hidden" name="id" value="{id}">
<button class="approve" name="decision" value="approved">Approve</button>
<button class="reject" name="decision" value="rejected">Reject</button>
</form>"""


def send_answer(callback_url, decision):
    url = callback_url.replace("//localhost:", f"//{HOST}:", 1)
    body = json.dumps({"decision": decision}).encode()
    request = Request(url, body, {"Content-Type": "application/json"}, method="POST")
    urlopen(request, timeout=10).close()


class Approvals(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def read_body(self):
        if self.headers.get("Transfer-Encoding", "").lower() != "chunked":
            return self.rfile.read(int(self.headers.get("Content-Length", 0)))
        body = b""
        while size := int(self.rfile.readline().split(b";")[0], 16):
            body += self.rfile.read(size)
            self.rfile.readline()
        self.rfile.readline()
        return body

    def reply(self, status, text="", location=None):
        data = text.encode()
        self.send_response(status)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        if location:
            self.send_header("Location", location)
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path != "/":
            return self.reply(404, "Not found")
        rows = ""
        for key, item in reversed(list(approvals.items())):
            decision = escape(item["decision"]) or BUTTONS.format(id=key)
            rows += f"<tr><td>{escape(item['invoice'])}</td><td>{item['time']}</td><td>{decision}</td></tr>"
        self.reply(200, PAGE.format(rows=rows or '<tr><td colspan="3">Nothing to approve</td></tr>'))

    def do_POST(self):
        body = self.read_body().decode("utf-8")
        if self.path == "/approvals":
            message = json.loads(body)
            approvals[uuid.uuid4().hex] = {
                "invoice": str(message["invoiceNumber"]),
                "callback": message["callbackUrl"],
                "time": datetime.now().strftime("%H:%M:%S"),
                "decision": "",
            }
            print("WAITING", message["invoiceNumber"], flush=True)
            return self.reply(200, "OK")
        if self.path == "/decide":
            form = parse_qs(body)
            item = approvals.get(form.get("id", [""])[0])
            decision = form.get("decision", [""])[0]
            if item and not item["decision"] and decision in ("approved", "rejected"):
                try:
                    send_answer(item["callback"], decision)
                    item["decision"] = decision
                    print("ANSWERED", item["invoice"], decision, flush=True)
                except OSError as error:
                    print("COULD NOT ANSWER", item["invoice"], error, flush=True)
                    return self.reply(502, f"Could not reach the Logic App: {escape(str(error))}")
            return self.reply(303, location="/")
        self.reply(404, "Not found")


print("Approvals page is ready", flush=True)
ThreadingHTTPServer(("0.0.0.0", int(os.environ.get("PORT", "8080"))), Approvals).serve_forever()