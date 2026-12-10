#!/usr/bin/env python3
"""A tiny OpenAI compatible server that streams a canned OpenUI Lang answer
over Server-Sent Events. Lets you test OpenUIChatClient with no API key:

    python3 tools/mock_openai_server.py 8765
    # then set the client's base_url to http://127.0.0.1:8765/v1
"""
import json
import sys
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

ANSWER = '''root = Card([header, body, actions])
header = CardHeader("Mock server", "Streamed over SSE")
body = TextContent("This answer came from **tools/mock_openai_server.py**. ✓")
actions = Buttons([Button("Again", @ToAssistant("Again please"))])
'''


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def send_chunk(self, data):
        self.wfile.write(b"%x\r\n%s\r\n" % (len(data), data))
        self.wfile.flush()
    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        req = json.loads(self.rfile.read(length) or b"{}")
        if self.headers.get("Authorization") != "Bearer test-key":
            self.send_response(401)
            body = json.dumps({"error": {"message": "bad key"}}).encode()
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Transfer-Encoding", "chunked")
        self.end_headers()
        system = req["messages"][0]["content"]
        sys.stderr.write("system prompt: %d chars, %d messages\n" % (len(system), len(req["messages"])))
        for i in range(0, len(ANSWER), 7):
            chunk = {"choices": [{"index": 0, "delta": {"content": ANSWER[i:i + 7]}}]}
            self.send_chunk(("data: " + json.dumps(chunk) + "\n\n").encode())
            time.sleep(0.01)
        self.send_chunk(b"data: [DONE]\n\n")
        self.send_chunk(b"")

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
    HTTPServer(("127.0.0.1", port), Handler).serve_forever()
