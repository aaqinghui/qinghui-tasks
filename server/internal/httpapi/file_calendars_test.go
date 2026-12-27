// Snapshots need their own workspace revision and an explicit read.
// Listing them must not transfer any event body or calendar name.
// Replayed writes are safe, and stale edits cannot revive tombstones.
package httpapi

import (
	"crypto/sha256"
	"fmt"
	"strings"
	"testing"
)

func TestFileCalendarTransfer(t *testing.T) {
	s, stop := newTestAPI(t)
	defer stop()
	c := planningCaller{t, s.Client(), s.URL, nil}
	const id = "10000000-0000-4000-8000-012345678901"
	const writer = "20000000-0000-4000-8000-012345678901"
	const body = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:a\r\nSUMMARY:PrivateMarker\r\nDTSTART;VALUE=DATE:20270101\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
	root := "/v1/file-calendars"
	path := root + "/" + id
	item := map[string]any{"id": id, "writer": writer, "clock": map[string]int{writer: 1}, "name": "SecretCalendar", "color": "#5574D6", "visibility": "calendar", "deleted": false, "digest": fmt.Sprintf("%x", sha256.Sum256([]byte(body)))}
	payload := map[string]any{"metadata": item, "content": body, "baseVersion": 0, "mutationId": "calendar-first"}
	for i := 0; i < 2; i++ {
		c.call("PUT", path, payload, 200)
	}
	list := fmt.Sprint(c.call("GET", root, nil, 200))
	if !strings.Contains(list, id) || strings.Contains(list, "PrivateMarker") || strings.Contains(list, "SecretCalendar") {
		t.Fatal("unsafe discovery")
	}
	if content := c.call("GET", path, nil, 200)["content"]; content != body {
		t.Fatal("content mismatch")
	}
	payload["mutationId"] = "stale-calendar"
	c.call("PUT", path, payload, 409)
	item["deleted"] = true
	item["digest"] = ""
	item["clock"] = map[string]int{writer: 2}
	item["name"] = ""
	payload["content"] = ""
	payload["baseVersion"] = 1
	payload["mutationId"] = "delete-calendar"
	c.call("PUT", path, payload, 200)
	if content := c.call("GET", path, nil, 200)["content"]; content != "" {
		t.Fatal("tombstone kept content")
	}
}
