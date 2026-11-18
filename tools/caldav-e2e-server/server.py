#!/usr/bin/env python3
"""Isolated CalDAV fixture for repository end-to-end tests."""

from __future__ import annotations

import argparse
import base64
import hashlib
import hmac
import json
import os
import re
import signal
import sqlite3
import sys
import threading
import time
import uuid
from dataclasses import dataclass
from datetime import date, datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import unquote, urlsplit
from xml.etree import ElementTree
from xml.sax.saxutils import escape


DAV_NS = "DAV:"
CALDAV_NS = "urn:ietf:params:xml:ns:caldav"
CS_NS = "http://calendarserver.org/ns/"
TZID = "Asia/Shanghai"


def now_utc() -> str:
    return datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")


def sha256_etag(data: str) -> str:
    return '"' + hashlib.sha256(data.encode("utf-8")).hexdigest() + '"'


def ics_escape(value: str) -> str:
    return (
        value.replace("\\", "\\\\")
        .replace(";", "\\;")
        .replace(",", "\\,")
        .replace("\r\n", "\\n")
        .replace("\n", "\\n")
    )


@dataclass
class FixtureCalendar:
    id: str
    slug: str
    name: str
    description: str
    color: str
    ctag: str
    position: int


@dataclass
class FixtureObject:
    id: str
    calendar_id: str
    href: str
    uid: str
    etag: str
    data: str


class Store:
    def __init__(self, path: Path) -> None:
        self.path = path
        self.lock = threading.Lock()
        self.conn = sqlite3.connect(str(path), check_same_thread=False)
        self.conn.row_factory = sqlite3.Row
        self._schema()

    def _schema(self) -> None:
        with self.lock, self.conn:
            self.conn.executescript(
                """
                CREATE TABLE IF NOT EXISTS calendars (
                  id TEXT PRIMARY KEY NOT NULL,
                  slug TEXT UNIQUE NOT NULL,
                  name TEXT NOT NULL,
                  description TEXT NOT NULL,
                  color TEXT NOT NULL,
                  ctag TEXT NOT NULL,
                  position INTEGER NOT NULL
                );
                CREATE TABLE IF NOT EXISTS objects (
                  id TEXT PRIMARY KEY NOT NULL,
                  calendar_id TEXT NOT NULL,
                  href TEXT UNIQUE NOT NULL,
                  uid TEXT NOT NULL,
                  etag TEXT NOT NULL,
                  data TEXT NOT NULL
                );
                CREATE INDEX IF NOT EXISTS objects_calendar ON objects(calendar_id);
                CREATE TABLE IF NOT EXISTS meta (
                  key TEXT PRIMARY KEY NOT NULL,
                  value TEXT NOT NULL
                );
                """
            )

    def count(self, table: str) -> int:
        with self.lock:
            row = self.conn.execute(f"SELECT COUNT(*) AS n FROM {table}").fetchone()
            return int(row["n"])

    def meta(self, key: str, fallback: str = "") -> str:
        with self.lock:
            row = self.conn.execute("SELECT value FROM meta WHERE key = ?", (key,)).fetchone()
            return str(row["value"]) if row is not None else fallback

    def set_meta(self, key: str, value: str) -> None:
        with self.lock, self.conn:
            self.conn.execute(
                "INSERT INTO meta (key, value) VALUES (?, ?) "
                "ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                (key, value),
            )

    def calendars(self) -> list[FixtureCalendar]:
        with self.lock:
            rows = self.conn.execute(
                "SELECT * FROM calendars ORDER BY position, slug"
            ).fetchall()
            return [FixtureCalendar(**dict(row)) for row in rows]

    def calendar_by_slug(self, slug: str) -> FixtureCalendar | None:
        with self.lock:
            row = self.conn.execute(
                "SELECT * FROM calendars WHERE slug = ?", (slug,)
            ).fetchone()
            return FixtureCalendar(**dict(row)) if row is not None else None

    def objects(self, calendar_id: str) -> list[FixtureObject]:
        with self.lock:
            rows = self.conn.execute(
                "SELECT * FROM objects WHERE calendar_id = ? ORDER BY href",
                (calendar_id,),
            ).fetchall()
            return [FixtureObject(**dict(row)) for row in rows]

    def object_by_href(self, href: str) -> FixtureObject | None:
        with self.lock:
            row = self.conn.execute(
                "SELECT * FROM objects WHERE href = ?", (href,)
            ).fetchone()
            return FixtureObject(**dict(row)) if row is not None else None

    def insert_calendar(self, calendar: FixtureCalendar) -> None:
        with self.lock, self.conn:
            self.conn.execute(
                "INSERT INTO calendars (id, slug, name, description, color, ctag, position) "
                "VALUES (?, ?, ?, ?, ?, ?, ?)",
                (
                    calendar.id,
                    calendar.slug,
                    calendar.name,
                    calendar.description,
                    calendar.color,
                    calendar.ctag,
                    calendar.position,
                ),
            )

    def insert_object(self, obj: FixtureObject) -> None:
        with self.lock, self.conn:
            self.conn.execute(
                "INSERT INTO objects (id, calendar_id, href, uid, etag, data) "
                "VALUES (?, ?, ?, ?, ?, ?)",
                (obj.id, obj.calendar_id, obj.href, obj.uid, obj.etag, obj.data),
            )

    def bump_ctag(self, calendar_id: str, nonce: str) -> str:
        with self.lock, self.conn:
            row = self.conn.execute(
                "SELECT value FROM meta WHERE key = 'ctag_seq'"
            ).fetchone()
            seq = int(row["value"]) + 1 if row is not None else 1
            self.conn.execute(
                "INSERT INTO meta (key, value) VALUES ('ctag_seq', ?) "
                "ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                (str(seq),),
            )
            ctag = f'"ctag-{nonce}-{seq}"'
            self.conn.execute(
                "UPDATE calendars SET ctag = ? WHERE id = ?", (ctag, calendar_id)
            )
            return ctag

    def close(self) -> None:
        with self.lock:
            self.conn.close()


class Fixture:
    def __init__(
        self,
        root: Path,
        user: str,
        password: str,
        admin_token: str,
        today: date,
        base_path: str,
        request_log: Path | None,
    ) -> None:
        self.store = Store(root)
        self.user = user
        self.password = password
        self.admin_token = admin_token
        self.today = today
        self.base_path = base_path.rstrip("/") or ""
        self.request_log = request_log
        self.log_lock = threading.Lock()
        self.nonce = self.store.meta("nonce")
        if not self.nonce:
            self.nonce = uuid.uuid4().hex[:10]
            self.store.set_meta("nonce", self.nonce)
        if self.store.count("calendars") == 0:
            self._seed()

    @property
    def principal_path(self) -> str:
        return f"{self.base_path}/principals/{self.user}/"

    @property
    def home_path(self) -> str:
        return f"{self.base_path}/calendars/{self.user}/"

    def calendar_path(self, slug: str) -> str:
        return f"{self.home_path}{slug}/"

    def _seed(self) -> None:
        work = FixtureCalendar(
            uuid.uuid4().hex,
            "work",
            "工作日程",
            "合成 CalDAV 工作日历",
            "#2F6FDE",
            f'"ctag-{self.nonce}-0"',
            1,
        )
        personal = FixtureCalendar(
            uuid.uuid4().hex,
            "personal",
            "个人日程",
            "合成 CalDAV 个人日历",
            "#2E9A63",
            f'"ctag-{self.nonce}-0"',
            2,
        )
        self.store.insert_calendar(work)
        self.store.insert_calendar(personal)
        self._add_timed(work, "review", self.today, "09:30", "10:30", "外部评审", "合成会议室 A")
        self._add_recurring(work, "daily", self.today + timedelta(days=1), "14:00", "15:00")
        self._add_timed(
            personal,
            "evening",
            self.today + timedelta(days=1),
            "18:00",
            "19:00",
            "晚间提醒",
            "线上合成会议室",
        )
        self._add_all_day(
            personal,
            "allday",
            self.today + timedelta(days=3),
            1,
            "全天活动",
        )
        self._add_all_day(
            personal,
            "trip",
            self.today + timedelta(days=5),
            3,
            "跨日行程",
        )

    def _add_timed(
        self,
        calendar: FixtureCalendar,
        key: str,
        day: date,
        start: str,
        end: str,
        summary: str,
        location: str,
    ) -> FixtureObject:
        uid = f"qh-caldav-{key}-{self.nonce}@example.invalid"
        start_raw = day.strftime("%Y%m%d") + "T" + start.replace(":", "") + "00"
        end_raw = day.strftime("%Y%m%d") + "T" + end.replace(":", "") + "00"
        lines = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//Qinghui CalDAV Fixture//CN",
            "CALSCALE:GREGORIAN",
            "BEGIN:VEVENT",
            f"UID:{uid}",
            f"DTSTAMP:{now_utc()}",
            f"DTSTART;TZID={TZID}:{start_raw}",
            f"DTEND;TZID={TZID}:{end_raw}",
            f"SUMMARY:{ics_escape(summary)}",
            f"LOCATION:{ics_escape(location)}",
            "DESCRIPTION:仅用于清辉清单 CalDAV 自动化验收",
            "STATUS:CONFIRMED",
            "END:VEVENT",
            "END:VCALENDAR",
            "",
        ]
        return self._insert(calendar, key, uid, "\r\n".join(lines))

    def _add_recurring(
        self,
        calendar: FixtureCalendar,
        key: str,
        day: date,
        start: str,
        end: str,
    ) -> None:
        uid = f"qh-caldav-{key}-{self.nonce}@example.invalid"
        start_raw = day.strftime("%Y%m%d") + "T" + start.replace(":", "") + "00"
        end_raw = day.strftime("%Y%m%d") + "T" + end.replace(":", "") + "00"
        lines = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//Qinghui CalDAV Fixture//CN",
            "CALSCALE:GREGORIAN",
            "BEGIN:VEVENT",
            f"UID:{uid}",
            f"DTSTAMP:{now_utc()}",
            f"DTSTART;TZID={TZID}:{start_raw}",
            f"DTEND;TZID={TZID}:{end_raw}",
            "RRULE:FREQ=DAILY;COUNT=3",
            "SUMMARY:每日同步",
            "DESCRIPTION:由本地 CalDAV 夹具提供的每日重复日程",
            "STATUS:CONFIRMED",
            "END:VEVENT",
            "END:VCALENDAR",
            "",
        ]
        self._insert(calendar, key, uid, "\r\n".join(lines))
        moved_day = day + timedelta(days=1)
        moved_start = moved_day.strftime("%Y%m%d") + "T160000"
        moved_end = moved_day.strftime("%Y%m%d") + "T170000"
        exception = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//Qinghui CalDAV Fixture//CN",
            "CALSCALE:GREGORIAN",
            "BEGIN:VEVENT",
            f"UID:{uid}",
            f"DTSTAMP:{now_utc()}",
            f"RECURRENCE-ID;TZID={TZID}:{start_raw}",
            f"DTSTART;TZID={TZID}:{moved_start}",
            f"DTEND;TZID={TZID}:{moved_end}",
            "SUMMARY:每日同步改期",
            "DESCRIPTION:单次改期例外",
            "STATUS:CONFIRMED",
            "END:VEVENT",
            "END:VCALENDAR",
            "",
        ]
        self._insert(calendar, key + "-override", uid, "\r\n".join(exception))

    def _add_all_day(
        self,
        calendar: FixtureCalendar,
        key: str,
        day: date,
        days: int,
        summary: str,
    ) -> None:
        uid = f"qh-caldav-{key}-{self.nonce}@example.invalid"
        lines = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//Qinghui CalDAV Fixture//CN",
            "CALSCALE:GREGORIAN",
            "BEGIN:VEVENT",
            f"UID:{uid}",
            f"DTSTAMP:{now_utc()}",
            f"DTSTART;VALUE=DATE:{day.strftime('%Y%m%d')}",
            f"DTEND;VALUE=DATE:{(day + timedelta(days=days)).strftime('%Y%m%d')}",
            f"SUMMARY:{ics_escape(summary)}",
            "DESCRIPTION:合成全天日程",
            "STATUS:CONFIRMED",
            "END:VEVENT",
            "END:VCALENDAR",
            "",
        ]
        self._insert(calendar, key, uid, "\r\n".join(lines))

    def _insert(self, calendar: FixtureCalendar, key: str, uid: str, data: str) -> FixtureObject:
        filename = re.sub(r"[^a-z0-9-]", "-", key.lower()) + ".ics"
        href = f"{self.calendar_path(calendar.slug)}{filename}"
        obj = FixtureObject(
            uuid.uuid4().hex,
            calendar.id,
            href,
            uid,
            sha256_etag(data),
            data,
        )
        self.store.insert_object(obj)
        self.store.bump_ctag(calendar.id, self.nonce)
        return obj

    def add_refresh_event(self) -> dict[str, str]:
        calendar = self.store.calendar_by_slug("work")
        if calendar is None:
            raise RuntimeError("work calendar is missing")
        day = self.today + timedelta(days=4)
        obj = self._add_timed(
            calendar,
            "refresh-" + uuid.uuid4().hex[:6],
            day,
            "11:00",
            "12:00",
            "刷新新增",
            "刷新会议室",
        )
        updated = self.store.calendar_by_slug("work")
        return {
            "href": obj.href,
            "etag": obj.etag,
            "ctag": updated.ctag if updated is not None else "",
            "uid": obj.uid,
        }

    def touch_calendar(self) -> dict[str, str]:
        calendar = self.store.calendar_by_slug("work")
        if calendar is None:
            raise RuntimeError("work calendar is missing")
        ctag = self.store.bump_ctag(calendar.id, self.nonce)
        return {"ctag": ctag}

    def log_request(
        self,
        method: str,
        path: str,
        status: int,
        depth: str,
        authenticated: bool,
        body_bytes: int,
    ) -> None:
        if self.request_log is None or path.startswith("/__fixture/"):
            return
        row = {
            "ts": datetime.now(timezone.utc).isoformat(timespec="milliseconds"),
            "method": method,
            "path": path,
            "status": status,
            "depth": depth,
            "authenticated": authenticated,
            "bodyBytes": body_bytes,
        }
        with self.log_lock:
            with self.request_log.open("a", encoding="utf-8") as handle:
                handle.write(json.dumps(row, ensure_ascii=False) + "\n")


def xml_multistatus(responses: list[str]) -> bytes:
    body = [
        '<?xml version="1.0" encoding="utf-8"?>',
        f'<D:multistatus xmlns:D="{DAV_NS}" xmlns:C="{CALDAV_NS}" xmlns:CS="{CS_NS}">',
    ]
    body.extend(responses)
    body.append("</D:multistatus>")
    return "\n".join(body).encode("utf-8")


def xml_response(href: str, props: list[str]) -> str:
    return (
        "<D:response>"
        f"<D:href>{escape(href)}</D:href>"
        "<D:propstat><D:prop>"
        + "".join(props)
        + "</D:prop><D:status>HTTP/1.1 200 OK</D:status></D:propstat>"
        "</D:response>"
    )


def prop_collection() -> str:
    return "<D:resourcetype><D:collection/></D:resourcetype>"


def prop_calendar_resourcetype() -> str:
    return "<D:resourcetype><D:collection/><C:calendar/></D:resourcetype>"


def calendar_props(calendar: FixtureCalendar) -> list[str]:
    return [
        prop_calendar_resourcetype(),
        f"<D:displayname>{escape(calendar.name)}</D:displayname>",
        f"<C:calendar-description>{escape(calendar.description)}</C:calendar-description>",
        "<C:supported-calendar-component-set><C:comp name=\"VEVENT\"/></C:supported-calendar-component-set>",
        "<C:max-resource-size>10485760</C:max-resource-size>",
        f"<CS:getctag>{escape(calendar.ctag)}</CS:getctag>",
    ]


def object_props(obj: FixtureObject, include_data: bool) -> list[str]:
    props = [
        f"<D:getetag>{escape(obj.etag)}</D:getetag>",
        "<D:getcontenttype>text/calendar; charset=utf-8</D:getcontenttype>",
    ]
    if include_data:
        props.append(f"<C:calendar-data>{escape(obj.data)}</C:calendar-data>")
    return props


class RequestHandler(BaseHTTPRequestHandler):
    fixture: Fixture

    def log_message(self, _format: str, *_args: object) -> None:
        return

    def _write(
        self,
        status: int,
        body: bytes = b"",
        content_type: str = "text/plain; charset=utf-8",
        headers: dict[str, str] | None = None,
    ) -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("DAV", "1, 3, calendar-access")
        if headers:
            for key, value in headers.items():
                self.send_header(key, value)
        self.end_headers()
        if body:
            self.wfile.write(body)

    def _auth(self) -> bool:
        raw = self.headers.get("Authorization", "")
        if not raw.lower().startswith("basic "):
            return False
        try:
            decoded = base64.b64decode(raw.split(" ", 1)[1], validate=True).decode("utf-8")
            user, password = decoded.split(":", 1)
        except (ValueError, UnicodeDecodeError):
            return False
        return hmac.compare_digest(user, self.fixture.user) and hmac.compare_digest(
            password, self.fixture.password
        )

    def _require_auth(self) -> bool:
        if self._auth():
            return True
        self._write(
            401,
            b"authentication required\n",
            headers={"WWW-Authenticate": 'Basic realm="Qinghui CalDAV Fixture"'},
        )
        return False

    def _body(self) -> bytes:
        length = int(self.headers.get("Content-Length", "0") or "0")
        return self.rfile.read(length) if length > 0 else b""

    def _path(self) -> str:
        raw = urlsplit(self.path).path
        return unquote(raw)

    def _finish_log(self, status: int, authenticated: bool, body_bytes: int) -> None:
        self.fixture.log_request(
            self.command,
            self._path(),
            status,
            self.headers.get("Depth", ""),
            authenticated,
            body_bytes,
        )

    def do_OPTIONS(self) -> None:
        if not self._require_auth():
            self._finish_log(401, False, 0)
            return
        self._write(
            200,
            headers={
                "Allow": "OPTIONS, PROPFIND, REPORT, GET, HEAD",
                "MS-Author-Via": "DAV",
            },
        )
        self._finish_log(200, True, 0)

    def do_PROPFIND(self) -> None:
        if not self._require_auth():
            self._finish_log(401, False, 0)
            return
        body = self._body()
        path = self._path()
        depth = self.headers.get("Depth", "0")
        responses = self._propfind_responses(path, depth)
        if responses is None:
            self._write(404, b"not found\n")
            self._finish_log(404, True, len(body))
            return
        payload = xml_multistatus(responses)
        self._write(207, payload, "application/xml; charset=utf-8")
        self._finish_log(207, True, len(body))

    def _propfind_responses(self, path: str, depth: str) -> list[str] | None:
        principal = self.fixture.principal_path
        home = self.fixture.home_path
        base = self.fixture.base_path.rstrip("/") or "/"
        if path in (base, self.fixture.base_path + "/"):
            return [
                xml_response(
                    path,
                    [
                        prop_collection(),
                        f"<D:current-user-principal><D:href>{escape(principal)}</D:href></D:current-user-principal>",
                    ],
                )
            ]
        if path == principal:
            return [
                xml_response(
                    path,
                    [
                        "<D:resourcetype><D:collection/><D:principal/></D:resourcetype>",
                        f"<C:calendar-home-set><D:href>{escape(home)}</D:href></C:calendar-home-set>",
                        "<D:displayname>Fixture User</D:displayname>",
                    ],
                )
            ]
        if path == home:
            responses = [
                xml_response(
                    path,
                    [
                        prop_collection(),
                        "<D:displayname>Calendars</D:displayname>",
                    ],
                )
            ]
            if depth != "0":
                for calendar in self.fixture.store.calendars():
                    responses.append(
                        xml_response(
                            self.fixture.calendar_path(calendar.slug),
                            calendar_props(calendar),
                        )
                    )
            return responses
        calendar = self._calendar_from_path(path)
        if calendar is not None:
            if depth == "0":
                return [
                    xml_response(
                        self.fixture.calendar_path(calendar.slug),
                        calendar_props(calendar),
                    )
                ]
            responses = [
                xml_response(
                    self.fixture.calendar_path(calendar.slug),
                    calendar_props(calendar),
                )
            ]
            for obj in self.fixture.store.objects(calendar.id):
                responses.append(
                    xml_response(
                        obj.href,
                        [
                            f"<D:getetag>{escape(obj.etag)}</D:getetag>",
                            "<D:getcontenttype>text/calendar; charset=utf-8</D:getcontenttype>",
                        ],
                    )
                )
            return responses
        obj = self.fixture.store.object_by_href(path)
        if obj is not None:
            return [xml_response(path, object_props(obj, False))]
        return None

    def do_REPORT(self) -> None:
        if not self._require_auth():
            self._finish_log(401, False, 0)
            return
        body = self._body()
        path = self._path()
        calendar = self._calendar_from_path(path)
        if calendar is None:
            self._write(404, b"calendar not found\n")
            self._finish_log(404, True, len(body))
            return
        try:
            root = ElementTree.fromstring(body)
        except ElementTree.ParseError:
            self._write(400, b"invalid xml\n")
            self._finish_log(400, True, len(body))
            return
        tag = root.tag.split("}", 1)[-1]
        responses: list[str] = []
        objects = {obj.href: obj for obj in self.fixture.store.objects(calendar.id)}
        if tag == "calendar-query":
            for href, obj in sorted(objects.items()):
                responses.append(
                    xml_response(
                        href,
                        [
                            f"<D:getetag>{escape(obj.etag)}</D:getetag>",
                            "<D:getcontenttype>text/calendar; charset=utf-8</D:getcontenttype>",
                        ],
                    )
                )
        elif tag == "calendar-multiget":
            for node in root.iter():
                if node.tag.split("}", 1)[-1] != "href":
                    continue
                href = unquote((node.text or "").strip())
                obj = objects.get(href)
                if obj is None:
                    responses.append(
                        f"<D:response><D:href>{escape(href)}</D:href>"
                        "<D:status>HTTP/1.1 404 Not Found</D:status></D:response>"
                    )
                    continue
                responses.append(xml_response(href, object_props(obj, True)))
        else:
            self._write(400, b"unsupported report\n")
            self._finish_log(400, True, len(body))
            return
        payload = xml_multistatus(responses)
        self._write(207, payload, "application/xml; charset=utf-8")
        self._finish_log(207, True, len(body))

    def do_GET(self) -> None:
        path = self._path()
        if path.startswith("/__fixture/"):
            self._fixture_api(path)
            return
        if not self._require_auth():
            self._finish_log(401, False, 0)
            return
        obj = self.fixture.store.object_by_href(path)
        if obj is None:
            self._write(404, b"not found\n")
            self._finish_log(404, True, 0)
            return
        if self.headers.get("If-None-Match") == obj.etag:
            self._write(304, b"", headers={"ETag": obj.etag})
            self._finish_log(304, True, 0)
            return
        self._write(
            200,
            obj.data.encode("utf-8"),
            "text/calendar; charset=utf-8",
            headers={"ETag": obj.etag},
        )
        self._finish_log(200, True, 0)

    def do_POST(self) -> None:
        path = self._path()
        if path.startswith("/__fixture/"):
            _ = self._body()
            self._fixture_api(path)
            return
        self._write(405, b"method not allowed\n", headers={"Allow": "GET, HEAD, OPTIONS, PROPFIND, REPORT"})

    def do_HEAD(self) -> None:
        if not self._require_auth():
            self._finish_log(401, False, 0)
            return
        obj = self.fixture.store.object_by_href(self._path())
        if obj is None:
            self._write(404, b"")
            self._finish_log(404, True, 0)
            return
        self._write(
            200,
            b"",
            "text/calendar; charset=utf-8",
            headers={"ETag": obj.etag},
        )
        self._finish_log(200, True, 0)

    def _calendar_from_path(self, path: str) -> FixtureCalendar | None:
        home = self.fixture.home_path
        if not path.startswith(home):
            return None
        slug = path[len(home):].strip("/").split("/", 1)[0]
        return self.fixture.store.calendar_by_slug(slug)

    def _fixture_api(self, path: str) -> None:
        if self.headers.get("X-Fixture-Admin-Token") != self.fixture.admin_token:
            self._write(403, b"forbidden\n")
            return
        if path == "/__fixture/stats":
            payload = {
                "calendars": self.fixture.store.count("calendars"),
                "objects": self.fixture.store.count("objects"),
                "user": self.fixture.user,
            }
            self._write(200, json.dumps(payload).encode("utf-8"), "application/json")
            return
        if path == "/__fixture/refresh-event" and self.command == "POST":
            created = self.fixture.add_refresh_event()
            self._write(200, json.dumps(created).encode("utf-8"), "application/json")
            return
        if path == "/__fixture/touch" and self.command == "POST":
            touched = self.fixture.touch_calendar()
            self._write(200, json.dumps(touched).encode("utf-8"), "application/json")
            return
        self._write(404, b"unknown fixture endpoint\n")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", required=True, type=Path)
    parser.add_argument("--user", required=True)
    parser.add_argument("--password", required=True)
    parser.add_argument("--admin-token", required=True)
    parser.add_argument("--today", required=True)
    parser.add_argument("--base-path", default="/dav")
    parser.add_argument("--port", type=int, default=0)
    parser.add_argument("--request-log", type=Path)
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    args.db.parent.mkdir(parents=True, exist_ok=True)
    if args.request_log is not None:
        args.request_log.parent.mkdir(parents=True, exist_ok=True)
        args.request_log.write_text("", encoding="utf-8")
    fixture = Fixture(
        args.db,
        args.user,
        args.password,
        args.admin_token,
        date.fromisoformat(args.today),
        args.base_path,
        args.request_log,
    )
    RequestHandler.fixture = fixture
    server = ThreadingHTTPServer(("127.0.0.1", args.port), RequestHandler)
    ready = {
        "url": f"http://127.0.0.1:{server.server_address[1]}{fixture.base_path}",
        "port": server.server_address[1],
        "calendars": fixture.store.count("calendars"),
        "objects": fixture.store.count("objects"),
    }
    print("QH_CALDAV_READY " + json.dumps(ready, ensure_ascii=False), flush=True)

    stop = threading.Event()

    def shutdown(_signum: int, _frame: object) -> None:
        stop.set()
        threading.Thread(target=server.shutdown, daemon=True).start()

    signal.signal(signal.SIGINT, shutdown)
    signal.signal(signal.SIGTERM, shutdown)
    try:
        server.serve_forever(poll_interval=0.2)
    finally:
        server.server_close()
        fixture.store.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
