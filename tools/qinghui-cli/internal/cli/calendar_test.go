package cli

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"testing"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/config"
)

func calendarApp(t *testing.T, handler http.HandlerFunc) (*App, string) {
	t.Helper()
	server := httptest.NewServer(handler)
	t.Cleanup(server.Close)
	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: server.URL, Token: "token", Timezone: "Asia/Shanghai", DeviceID: "calendar-test",
	}); err != nil {
		t.Fatal(err)
	}
	return app, configPath
}

func TestCalendarEventsRequestsWindowAndPrintsJSON(t *testing.T) {
	var from, to string
	app, configPath := calendarApp(t, func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodGet || r.URL.Path != "/v1/external-events" {
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
		from = r.URL.Query().Get("from")
		to = r.URL.Query().Get("to")
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]any{
			"events": []map[string]any{
				{
					"id": "evt_1", "title": "飞书评审", "sourceName": "飞书",
					"calendarName": "项目日历", "startDate": "2026-12-10",
					"endDate": "2026-12-10", "startTime": "14:00", "endTime": "15:00",
					"allDay": false, "status": "confirmed",
				},
			},
			"from": "2026-12-01", "to": "2026-12-31",
		})
	})
	err := runApp(t, app, "--config", configPath, "--json", "calendar", "events",
		"--from", "2026-12-01", "--to", "2026-12-31")
	if err != nil {
		t.Fatal(err)
	}
	if from != "2026-12-01" || to != "2026-12-31" {
		t.Fatalf("window = %s..%s", from, to)
	}
	var output struct {
		Events []struct {
			Title      string `json:"title"`
			SourceName string `json:"sourceName"`
		} `json:"events"`
		From      string `json:"from"`
		To        string `json:"to"`
		Truncated bool   `json:"truncated"`
		Total     int    `json:"total"`
	}
	if err := json.Unmarshal(app.Out.(*bytes.Buffer).Bytes(), &output); err != nil {
		t.Fatalf("output is not JSON: %v", err)
	}
	if len(output.Events) != 1 || output.Events[0].Title != "飞书评审" ||
		output.Events[0].SourceName != "飞书" {
		t.Fatalf("events = %#v", output.Events)
	}
	if output.From != "2026-12-01" || output.To != "2026-12-31" ||
		output.Truncated || output.Total != 1 {
		t.Fatalf("output = %#v", output)
	}
}

func TestCalendarEventsFiltersAndTruncates(t *testing.T) {
	app, configPath := calendarApp(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]any{
			"events": []map[string]any{
				{"id": "evt_1", "title": "飞书评审", "sourceName": "飞书", "startDate": "2026-12-10", "endDate": "2026-12-10"},
				{"id": "evt_2", "title": "飞书周会", "sourceName": "飞书", "startDate": "2026-12-11", "endDate": "2026-12-11"},
				{"id": "evt_3", "title": "外部培训", "sourceName": "团队 ICS", "startDate": "2026-12-12", "endDate": "2026-12-12"},
			},
			"from": "2026-12-01", "to": "2026-12-31",
		})
	})
	err := runApp(t, app, "--config", configPath, "--json", "calendar", "events",
		"--from", "2026-12-01", "--to", "2026-12-31", "--query", "飞书", "--limit", "1")
	if err != nil {
		t.Fatal(err)
	}
	var output struct {
		Events    []map[string]any `json:"events"`
		Truncated bool             `json:"truncated"`
		Total     int              `json:"total"`
	}
	if err := json.Unmarshal(app.Out.(*bytes.Buffer).Bytes(), &output); err != nil {
		t.Fatalf("output is not JSON: %v", err)
	}
	if len(output.Events) != 1 || output.Events[0]["title"] != "飞书评审" {
		t.Fatalf("events = %#v", output.Events)
	}
	if !output.Truncated || output.Total != 2 {
		t.Fatalf("truncated=%v total=%d", output.Truncated, output.Total)
	}
}

func TestCalendarEventsDerivesMissingWindow(t *testing.T) {
	var from, to string
	app, configPath := calendarApp(t, func(w http.ResponseWriter, r *http.Request) {
		from = r.URL.Query().Get("from")
		to = r.URL.Query().Get("to")
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]any{"events": []any{}, "from": from, "to": to})
	})
	if err := runApp(t, app, "--config", configPath, "--json", "calendar", "events",
		"--from", "2026-12-01"); err != nil {
		t.Fatal(err)
	}
	if from != "2026-12-01" || to != "2027-03-01" {
		t.Fatalf("window = %s..%s", from, to)
	}
}

func TestCalendarEventsRejectsInvalidWindowAndLimit(t *testing.T) {
	app, configPath := calendarApp(t, func(w http.ResponseWriter, r *http.Request) {
		t.Error("invalid arguments must not reach the server")
	})
	cases := [][]string{
		{"calendar", "events", "--from", "2026-12-31", "--to", "2026-12-01"},
		{"calendar", "events", "--from", "2026/12/01"},
		{"calendar", "events", "--limit", "0"},
		{"calendar", "events", "--limit", "1001"},
	}
	for _, args := range cases {
		err := runApp(t, app, append([]string{"--config", configPath, "--json"}, args...)...)
		if err == nil {
			t.Fatalf("expected usage error for %v", args)
		}
		if mapped := MapError(err); mapped.Code != "USAGE" || mapped.ExitCode != 2 {
			t.Fatalf("%v mapped = %s/%d", args, mapped.Code, mapped.ExitCode)
		}
	}
}
