import http.server


class Metrics(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        with open("/tmp/metrics", "a") as log:
            log.write(repr(body) + "\n")
        self.send_response(200)
        content_type = self.headers.get("Content-Type", "")
        answer = b""
        if "json" in content_type:
            answer = b"{}"
        elif "cbor" in content_type:
            answer = b"\xa0"
            self.send_header("smithy-protocol", "rpc-v2-cbor")
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(answer)))
        self.end_headers()
        self.wfile.write(answer)

    def log_message(self, *_):
        pass


http.server.HTTPServer(("127.0.0.1", 9999), Metrics).serve_forever()
