#!/usr/bin/env python3
"""Self-test the local CalDAV fixture without a device or Qinghui server."""

from __future__ import annotations

import argparse
import base64
import importlib.util
import json
import pathlib
import secrets
import shutil
import sys
import tempfile
import threading
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET
from datetime import date


HERE = pathlib.Path(__file__).resolve().parent
DAV_NS = "DAV:"
CALDAV_NS = "urn:ietf:params:xml:ns:caldav"
CS_NS = "http://calendarserver.org/ns/"


def load_fixture():
    spec = importlib.util.spec_from_file_location("caldav_fixture", HERE / "server.py")
    if spec is None or spec.loader is None:
        raise RuntimeError("cannot load server.py")
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


def request(
    url: str,
    auth: str,
    method: str,
    path: str,
    depth: str = "0",
    body: bytes | None = None,
) -> tuple[int, dict[str, str], bytes]:
    headers = {
        "Authorization": f"Basic {auth}",
        "Content-Type": "application/xml; charset=utf-8",
    }
    if depth:
        headers["Depth"] = depth
    if path.startswith("/dav"):
        target = url.rsplit("/dav", 1)[0] + path
    else:
        target = url + path
    req = urllib.request.Request(target, data=body, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=10) as response:
            return response.status, dict(response.headers), response.read()
    except urllib.error.HTTPError as error:
        return error.code, dict(error.headers), error.read()


def first_href(root: ET.Element, parent_tag: str) -> str:
    parent = root.find(f".//{parent_tag}")
    if parent is None:
        return ""
    href = parent.find(f"{{{DAV_NS}}}href")
    return href.text.strip() if href is not None and href.text else ""


def summarize(log_path: pathlib.Path, user: str) -> dict[str, object]:
    rows = []
    if log_path.exists():
        for line in log_path.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            row = json.loads(line)
            path = str(row.get("path", ""))
            path = path.replace(f"/dav/calendars/{user}/", "/dav/calendars/{user}/")
            path = path.replace(f"/dav/principals/{user}/", "/dav/principals/{user}/")
            rows.append(
                {
                    "method": row.get("method"),
                    "path": path,
                    "status": row.get("status"),
                    "depth": row.get("depth"),
                    "authenticated": row.get("authenticated"),
                }
            )
    by_method: dict[str, int] = {}
    by_status: dict[str, int] = {}
    paths: dict[str, int] = {}
    for row in rows:
        method = str(row["method"])
        status = str(row["status"])
        path = str(row["path"])
        by_method[method] = by_method.get(method, 0) + 1
        by_status[status] = by_status.get(status, 0) + 1
        paths[path] = paths.get(path, 0) + 1
    return {
        "total": len(rows),
        "byMethod": by_method,
        "byStatus": by_status,
        "paths": paths,
        "containsSecrets": False,
        "redaction": [
            "Authorization headers are never logged",
            "fixture user is replaced with {user}",
            "loopback port is omitted",
        ],
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=pathlib.Path)
    args = parser.parse_args()
    root = pathlib.Path(tempfile.mkdtemp(prefix="qh-caldav-selftest-"))
    fixture_mod = load_fixture()
    checks: list[dict[str, object]] = []
    server = None
    fixture = None
    try:
        user = "selftest-user"
        password = "selftest-" + secrets.token_hex(8)
        admin = "selftest-admin"
        fixture = fixture_mod.Fixture(
            root / "fixture.db",
            user,
            password,
            admin,
            date.today(),
            "/dav",
            root / "requests.jsonl",
        )
        fixture_mod.RequestHandler.fixture = fixture
        server = fixture_mod.ThreadingHTTPServer(("127.0.0.1", 0), fixture_mod.RequestHandler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        url = f"http://127.0.0.1:{server.server_address[1]}/dav"
        auth = base64.b64encode(f"{user}:{password}".encode("utf-8")).decode("ascii")

        def mark(key: str, passed: bool, detail: str) -> None:
            checks.append({"id": key, "passed": passed, "detail": detail})
            if not passed:
                raise AssertionError(f"{key}: {detail}")

        req = urllib.request.Request(url, method="PROPFIND")
        try:
            urllib.request.urlopen(req, timeout=10)
            status = 200
        except urllib.error.HTTPError as error:
            status = error.code
        mark("basic_auth_required", status == 401, "PROPFIND without credentials returns 401")

        status, _, body = request(url, auth, "PROPFIND", "")
        root_xml = ET.fromstring(body)
        principal = first_href(root_xml, f"{{{DAV_NS}}}current-user-principal")
        mark(
            "current_user_principal",
            status == 207 and principal == f"/dav/principals/{user}/",
            "current-user-principal is discoverable",
        )

        status, _, body = request(url, auth, "PROPFIND", principal)
        if status != 207:
            raise AssertionError(f"principal PROPFIND returned {status}: {body[:200]!r}")
        home = first_href(ET.fromstring(body), f"{{{CALDAV_NS}}}calendar-home-set")
        mark(
            "calendar_home",
            status == 207 and home == f"/dav/calendars/{user}/",
            "calendar-home-set is discoverable",
        )

        status, _, body = request(url, auth, "PROPFIND", home, depth="1")
        home_xml = ET.fromstring(body)
        calendar_paths = []
        ctags: dict[str, str] = {}
        for response in home_xml.findall(f"{{{DAV_NS}}}response"):
            href_node = response.find(f"{{{DAV_NS}}}href")
            if href_node is None or not href_node.text:
                continue
            href = href_node.text.strip()
            if href.endswith("/work/") or href.endswith("/personal/"):
                calendar_paths.append(href)
                ctag = response.find(f".//{{{CS_NS}}}getctag")
                if ctag is not None and ctag.text:
                    ctags[href] = ctag.text
        mark(
            "multi_calendar_and_ctag",
            status == 207 and len(calendar_paths) == 2 and len(ctags) == 2,
            "two calendars and two ctags are returned",
        )

        query = (
            '<?xml version="1.0" encoding="utf-8"?>'
            f'<C:calendar-query xmlns:D="{DAV_NS}" xmlns:C="{CALDAV_NS}">'
            "<D:prop><D:getcontenttype/></D:prop>"
            '<C:filter><C:comp-filter name="VCALENDAR">'
            '<C:comp-filter name="VEVENT"/></C:comp-filter></C:filter>'
            "</C:calendar-query>"
        ).encode("utf-8")
        work = f"/dav/calendars/{user}/work/"
        status, _, body = request(url, auth, "REPORT", work, depth="1", body=query)
        query_xml = ET.fromstring(body)
        hrefs = []
        etags = []
        for response in query_xml.findall(f"{{{DAV_NS}}}response"):
            href = response.find(f"{{{DAV_NS}}}href")
            etag = response.find(f".//{{{DAV_NS}}}getetag")
            if href is not None and href.text:
                hrefs.append(href.text.strip())
            if etag is not None and etag.text:
                etags.append(etag.text.strip())
        mark(
            "calendar_query",
            status == 207 and len(hrefs) >= 3 and len(etags) == len(hrefs),
            "calendar-query returns VEVENT hrefs and ETags",
        )

        multiget = (
            '<?xml version="1.0" encoding="utf-8"?>'
            f'<C:calendar-multiget xmlns:D="{DAV_NS}" xmlns:C="{CALDAV_NS}">'
            "<D:prop><C:calendar-data/></D:prop>"
            + "".join(f"<D:href>{href}</D:href>" for href in hrefs)
            + "</C:calendar-multiget>"
        ).encode("utf-8")
        status, _, body = request(url, auth, "REPORT", work, depth="1", body=multiget)
        mark(
            "calendar_multiget",
            status == 207 and b"BEGIN:VCALENDAR" in body and b"BEGIN:VEVENT" in body,
            "calendar-multiget returns synthetic VEVENT data",
        )

        status, headers, body = request(url, auth, "GET", hrefs[0], depth="")
        etag = next(
            (value for key, value in headers.items() if key.lower() == "etag"),
            "",
        )
        mark(
            "get_etag",
            status == 200 and etag in etags and b"BEGIN:VEVENT" in body,
            "GET returns VEVENT with ETag",
        )
        conditional = urllib.request.Request(
            f"http://127.0.0.1:{server.server_address[1]}{hrefs[0]}",
            headers={"Authorization": f"Basic {auth}", "If-None-Match": etag},
            method="GET",
        )
        try:
            with urllib.request.urlopen(conditional, timeout=10) as response:
                conditional_status = response.status
        except urllib.error.HTTPError as error:
            conditional_status = error.code
        mark("conditional_get", conditional_status == 304, "If-None-Match returns 304")

        touch = urllib.request.Request(
            f"http://127.0.0.1:{server.server_address[1]}/__fixture/touch",
            data=b"{}",
            headers={"X-Fixture-Admin-Token": admin},
            method="POST",
        )
        with urllib.request.urlopen(touch, timeout=10) as response:
            touched = json.loads(response.read().decode("utf-8"))
        mark(
            "ctag_changes",
            touched.get("ctag") != ctags.get(work),
            "ctag changes after a fixture mutation",
        )

        summary = summarize(root / "requests.jsonl", user)
        result = {
            "status": "pass",
            "scenarioPassed": len(checks),
            "scenarioTotal": len(checks),
            "scenarios": checks,
            "requests": summary,
            "capabilities": {
                "principal": True,
                "calendarHome": True,
                "propfind": True,
                "calendarQuery": True,
                "calendarMultiget": True,
                "get": True,
                "etag": True,
                "ctag": True,
                "basicAuth": True,
                "syntheticVevent": True,
            },
        }
        if args.output is not None:
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(
                json.dumps(result, ensure_ascii=False, indent=2) + "\n",
                encoding="utf-8",
            )
        print(json.dumps(result, ensure_ascii=False))
        return 0
    finally:
        if server is not None:
            server.shutdown()
            server.server_close()
        if fixture is not None:
            fixture.store.close()
        shutil.rmtree(root, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main())
