package external

import (
	"context"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestCalDAVQueryAndMultigetTolerateInvalidETag(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		body, _ := io.ReadAll(r.Body)
		w.Header().Set("Content-Type", "application/xml; charset=utf-8")
		w.WriteHeader(207)
		if strings.Contains(string(body), "calendar-query") {
			_, _ = io.WriteString(w, `<?xml version="1.0" encoding="utf-8"?>
<D:multistatus xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
  <D:response>
    <D:href>/cal/event-1.ics</D:href>
    <D:propstat>
      <D:prop><D:getetag>W/"invalid</D:getetag></D:prop>
      <D:status>HTTP/1.1 200 OK</D:status>
    </D:propstat>
  </D:response>
</D:multistatus>`)
			return
		}
		_, _ = io.WriteString(w, `<?xml version="1.0" encoding="utf-8"?>
<D:multistatus xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
  <D:response>
    <D:href>/cal/event-1.ics</D:href>
    <D:propstat>
      <D:prop><C:calendar-data>BEGIN:VCALENDAR
VERSION:2.0
BEGIN:VEVENT
UID:smoke
DTSTAMP:20260101T000000Z
DTSTART:20261116T090000Z
DTEND:20261116T100000Z
SUMMARY:CalDAV 测试
END:VEVENT
END:VCALENDAR
</C:calendar-data></D:prop>
      <D:status>HTTP/1.1 200 OK</D:status>
    </D:propstat>
  </D:response>
</D:multistatus>`)
	}))
	defer server.Close()

	ctx := context.Background()
	paths, err := listCalendarObjectPaths(ctx, server.Client(), server.URL, "user", "pass", "/cal/")
	if err != nil {
		t.Fatal(err)
	}
	if len(paths) != 1 || paths[0] != "/cal/event-1.ics" {
		t.Fatalf("paths = %#v", paths)
	}
	objects, err := fetchCalendarObjects(ctx, server.Client(), server.URL, "user", "pass", "/cal/", paths)
	if err != nil {
		t.Fatal(err)
	}
	if len(objects) != 1 || !strings.Contains(string(objects[0]), "SUMMARY:CalDAV 测试") {
		t.Fatalf("objects = %#v", objects)
	}
}
