#!/usr/bin/env python3
"""本机网页预览：静态页来自 build/web，接口转到线上。

线上服务没有开放跨域，浏览器只能请求当前页面的地址。
本脚本在 127.0.0.1:8787 提供页面，并把 /app、/school、/files、/websocket
原样转到 https://art-api.yyzl0931.com，/exam-cdn/... 去掉前缀转到
https://exam-cdn.yyzl0931.com。演示账号仍由页面里的演示数据应答，
不会打到这里。
"""

from __future__ import annotations

import argparse
import http.client
import select
import socket
import ssl
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

UPSTREAM_HOST = "art-api.yyzl0931.com"
UPSTREAM_PORT = 443
# 阅卷图片 CDN 同样不回跨域头，网页版把它的地址改成 /exam-cdn/...，这里去掉前缀转过去。
EXAM_CDN_PREFIX = "/exam-cdn"
EXAM_CDN_HOST = "exam-cdn.yyzl0931.com"
PROXY_PREFIXES = ("/app", "/school", "/files", "/websocket", EXAM_CDN_PREFIX)
HOP_BY_HOP = {
    "connection",
    "keep-alive",
    "proxy-authenticate",
    "proxy-authorization",
    "te",
    "trailers",
    "transfer-encoding",
    "upgrade",
    "content-length",
    "host",
}
# Flutter 网页产物不带内容哈希，只有渲染引擎和字体这类大而几乎不变的文件长期缓存；
# 其余仍是 no-cache（走 Last-Modified 协商，没变时 304）。
LONG_CACHE_PREFIXES = ("/canvaskit/", "/assets/fonts/", "/assets/assets/fonts/")
LONG_CACHE = "public, max-age=604800"


def should_proxy(path: str) -> bool:
    target = urlsplit(path).path
    return any(
        target == prefix or target.startswith(prefix + "/")
        for prefix in PROXY_PREFIXES
    )


def upstream_for(path: str) -> tuple[str, str]:
    """返回 (上游域名, 上游请求路径)。"""
    if path.startswith(EXAM_CDN_PREFIX + "/"):
        return EXAM_CDN_HOST, path[len(EXAM_CDN_PREFIX):]
    return UPSTREAM_HOST, path


class PreviewHandler(SimpleHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def end_headers(self) -> None:
        if not should_proxy(self.path):
            target = urlsplit(self.path).path
            long_cache = target.startswith(LONG_CACHE_PREFIXES)
            self.send_header("Cache-Control", LONG_CACHE if long_cache else "no-cache")
        super().end_headers()

    def do_GET(self) -> None:  # noqa: N802
        if should_proxy(self.path):
            self._proxy()
        else:
            super().do_GET()

    def do_HEAD(self) -> None:  # noqa: N802
        if should_proxy(self.path):
            self._proxy()
        else:
            super().do_HEAD()

    def do_POST(self) -> None:  # noqa: N802
        self._proxy_or_reject()

    def do_PUT(self) -> None:  # noqa: N802
        self._proxy_or_reject()

    def do_PATCH(self) -> None:  # noqa: N802
        self._proxy_or_reject()

    def do_DELETE(self) -> None:  # noqa: N802
        self._proxy_or_reject()

    def do_OPTIONS(self) -> None:  # noqa: N802
        self._proxy_or_reject()

    def _proxy_or_reject(self) -> None:
        if should_proxy(self.path):
            self._proxy()
            return
        body = (
            '{"code":501,"msg":"本地预览不接受这个请求","data":null}'
        ).encode()
        self.send_response(501)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _proxy(self) -> None:
        if self.headers.get("Upgrade", "").lower() == "websocket":
            self._proxy_websocket()
            return
        length = int(self.headers.get("Content-Length", "0") or 0)
        body = self.rfile.read(length) if length else None
        headers = {
            key: value
            for key, value in self.headers.items()
            if key.lower() not in HOP_BY_HOP and key.lower() != "accept-encoding"
        }
        host, path = upstream_for(self.path)
        if host == EXAM_CDN_HOST:
            # CDN 是公开静态文件，不把本站的登录头带过去。
            headers = {
                key: value
                for key, value in headers.items()
                if key.lower() not in {"authorization", "cookie"}
                and not key.lower().endswith("-token")
            }
        try:
            status, upstream_headers, payload = self._fetch(
                host, path, headers, body
            )
        except OSError as error:
            message = f'{{"code":502,"msg":"线上服务暂时连不上","data":null}}'
            payload = message.encode()
            self.send_response(502)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)
            self.log_error("upstream %s", error)
            return

        self.send_response(status)
        for key, value in upstream_headers:
            if key.lower() in HOP_BY_HOP:
                continue
            self.send_header(key, value)
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(payload)

    def _fetch(self, host: str, path: str, headers: dict, body: bytes | None):
        conn = http.client.HTTPSConnection(host, UPSTREAM_PORT, timeout=60)
        try:
            conn.request(
                self.command, path, body=body, headers={**headers, "Host": host}
            )
            response = conn.getresponse()
            return response.status, response.getheaders(), response.read()
        finally:
            conn.close()

    def _proxy_websocket(self) -> None:
        context = ssl.create_default_context()
        try:
            raw = socket.create_connection((UPSTREAM_HOST, UPSTREAM_PORT), 20)
            upstream = context.wrap_socket(raw, server_hostname=UPSTREAM_HOST)
        except OSError as error:
            self.send_error(502, "线上服务暂时连不上")
            self.log_error("websocket %s", error)
            return

        # 线上的长连接只接受不带 Origin 的握手（iPad 原生不带），浏览器带的本机 Origin 会被 403，转发时去掉。
        lines = [f"{self.command} {self.path} HTTP/1.1", f"Host: {UPSTREAM_HOST}"]
        for key, value in self.headers.items():
            if key.lower() in {"host", "content-length", "origin"}:
                continue
            lines.append(f"{key}: {value}")
        try:
            upstream.sendall(("\r\n".join(lines) + "\r\n\r\n").encode("iso-8859-1"))
            buffered = b""
            while b"\r\n\r\n" not in buffered:
                chunk = upstream.recv(4096)
                if not chunk:
                    break
                buffered += chunk
        except OSError as error:
            upstream.close()
            self.send_error(502, "线上服务暂时连不上")
            self.log_error("websocket %s", error)
            return

        head, _, rest = buffered.partition(b"\r\n\r\n")
        self.close_connection = True
        self.wfile.write(head + b"\r\n\r\n" + rest)
        self.wfile.flush()
        if b" 101 " not in head.split(b"\r\n", 1)[0]:
            upstream.close()
            return
        self._tunnel(upstream)

    def _tunnel(self, upstream: socket.socket) -> None:
        client = self.connection
        client.setblocking(False)
        upstream.setblocking(False)
        pair = [client, upstream]
        try:
            while True:
                readable, _, _ = select.select(pair, [], [], 120)
                if not readable:
                    return
                for sock in readable:
                    other = upstream if sock is client else client
                    data = sock.recv(65536)
                    if not data:
                        return
                    other.sendall(data)
        except OSError:
            return
        finally:
            try:
                upstream.close()
            except OSError:
                pass


def main() -> None:
    root = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description="预览网页并转发接口到线上")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8787)
    parser.add_argument(
        "--directory",
        default=str(root / "build" / "web"),
        help="静态页目录，默认 build/web",
    )
    args = parser.parse_args()
    directory = str(Path(args.directory).resolve())

    class BoundHandler(PreviewHandler):
        def __init__(self, *handler_args, **kwargs):
            super().__init__(*handler_args, directory=directory, **kwargs)

    server = ThreadingHTTPServer((args.host, args.port), BoundHandler)
    print(
        f"预览 http://{args.host}:{args.port}/  静态 {directory}  接口 https://{UPSTREAM_HOST}/",
        flush=True,
    )
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("停止", flush=True)
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
