"""Stand-in for Jira, Confluence and GitHub: HTTPS only, reports the Host it was asked for. Serves one git repository."""
import base64
import http.server
import json
import os
import ssl
import subprocess

BLOB = b"\xa5" * 2**20
GIT_AUTH = "Basic " + base64.b64encode(b"x-access-token:test-git-token").decode()


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def reply(self, status, body, headers=()):
        self.send_response(status)
        for name, value in headers:
            self.send_header(name, value)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def git(self, body):
        """Private repository, as on GitHub: asks for the token, then hands over to git's own server."""
        if self.headers.get("Authorization") != GIT_AUTH:
            return self.reply(401, b"", [("WWW-Authenticate", 'Basic realm="git"')])
        path, _, query = self.path.partition("?")
        env = {
            "PATH": os.environ["PATH"], "GIT_PROJECT_ROOT": "/repos", "GIT_HTTP_EXPORT_ALL": "1",
            "REQUEST_METHOD": self.command, "PATH_INFO": path, "QUERY_STRING": query,
            "CONTENT_TYPE": self.headers.get("Content-Type", ""), "CONTENT_LENGTH": str(len(body)),
            "HTTP_CONTENT_ENCODING": self.headers.get("Content-Encoding", ""),
            "GIT_PROTOCOL": self.headers.get("Git-Protocol", ""),
        }
        output = subprocess.run(["git", "http-backend"], input=body, env=env, stdout=subprocess.PIPE, check=True).stdout
        head, _, content = output.partition(b"\r\n\r\n")
        headers = [line.split(": ", 1) for line in head.decode().split("\r\n")]
        status = next((int(value.split()[0]) for name, value in headers if name == "Status"), 200)
        self.reply(status, content, [h for h in headers if h[0] != "Status"])

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        if self.path.startswith("/acme/app.git/"):
            return self.git(body)
        self.reply(201, json.dumps({"host": self.headers["Host"], "body": body.decode()}).encode())

    def do_GET(self):
        if self.path.startswith("/acme/app.git/"):
            return self.git(b"")
        if self.path == "/big":
            self.send_response(200)
            self.send_header("Content-Length", str(200 * len(BLOB)))
            self.end_headers()
            for _ in range(200):
                self.wfile.write(BLOB)
            return
        body = json.dumps({"host": self.headers["Host"], "auth": self.headers.get("Authorization")}).encode()
        self.reply(200, body)


server = http.server.ThreadingHTTPServer(("", 443), Handler)
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain("/test/corp.crt", "/test/corp.key")
server.socket = context.wrap_socket(server.socket, server_side=True)
server.serve_forever()
