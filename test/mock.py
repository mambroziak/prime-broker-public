"""Stand-in for Jira, Confluence and GitHub: HTTPS only, reports the Host it was asked for."""
import http.server
import json
import ssl

BLOB = b"\xa5" * 2**20


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def do_GET(self):
        if self.path == "/big":
            self.send_response(200)
            self.send_header("Content-Length", str(200 * len(BLOB)))
            self.end_headers()
            for _ in range(200):
                self.wfile.write(BLOB)
            return
        body = json.dumps({"host": self.headers["Host"], "auth": self.headers.get("Authorization")}).encode()
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


server = http.server.ThreadingHTTPServer(("", 443), Handler)
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain("/test/corp.crt", "/test/corp.key")
server.socket = context.wrap_socket(server.socket, server_side=True)
server.serve_forever()
