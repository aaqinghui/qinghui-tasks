package cli

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/config"
)

func externalListApp(t *testing.T, handler http.HandlerFunc) (*App, string) {
	t.Helper()
	server := httptest.NewServer(handler)
	t.Cleanup(server.Close)
	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: server.URL, Token: "token", Timezone: "Asia/Shanghai", DeviceID: "list-test",
	}); err != nil {
		t.Fatal(err)
	}
	return app, configPath
}

func writeTaskListResponse(t *testing.T, w http.ResponseWriter) {
	t.Helper()
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]any{
		"tasks": []map[string]any{
			{
				"id": "task_1234567890", "title": "交周报", "status": "open",
				"completed": false, "projectId": "work", "version": 1,
				"dueDate": "2026-12-09", "dueTime": "09:00",
			},
		},
		"revision": 7,
	})
}

func writeExternalEventsResponse(t *testing.T, w http.ResponseWriter) {
	t.Helper()
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]any{
		"events": []map[string]any{
			{
				"id": "evt_feishu_1", "title": "飞书评审", "sourceName": "飞书",
				"calendarName": "项目日历", "startDate": "2026-12-10", "endDate": "2026-12-10",
				"startTime": "14:00", "endTime": "15:00", "allDay": false, "status": "confirmed",
			},
		},
		"from": "2026-12-01", "to": "2026-12-31",
	})
}

func TestTaskListReturnsExternalEventsBesideTasks(t *testing.T) {
	app, configPath := externalListApp(t, func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/v1/tasks":
			writeTaskListResponse(t, w)
		case "/v1/external-events":
			writeExternalEventsResponse(t, w)
		default:
			t.Errorf("unexpected path: %s", r.URL.Path)
		}
	})
	if err := runApp(t, app, "--config", configPath, "--json", "task", "list",
		"--from", "2026-12-01", "--to", "2026-12-31"); err != nil {
		t.Fatal(err)
	}
	var output struct {
		Tasks          []map[string]any `json:"tasks"`
		ExternalEvents []map[string]any `json:"externalEvents"`
		External       struct {
			Status    string `json:"status"`
			From      string `json:"from"`
			To        string `json:"to"`
			ReadOnly  bool   `json:"readOnly"`
			Available bool   `json:"available"`
		} `json:"external"`
	}
	if err := json.Unmarshal(app.Out.(*bytes.Buffer).Bytes(), &output); err != nil {
		t.Fatalf("output is not JSON: %v", err)
	}
	if len(output.Tasks) != 1 || output.Tasks[0]["id"] != "task_1234567890" {
		t.Fatalf("tasks = %#v", output.Tasks)
	}
	if len(output.ExternalEvents) != 1 || output.ExternalEvents[0]["title"] != "飞书评审" {
		t.Fatalf("externalEvents = %#v", output.ExternalEvents)
	}
	if output.ExternalEvents[0]["id"] != "external::evt_feishu_1" {
		t.Fatalf("external event id = %#v", output.ExternalEvents[0]["id"])
	}
	if output.ExternalEvents[0]["readOnly"] != true ||
		output.ExternalEvents[0]["source"] != "external_calendar" {
		t.Fatalf("external event markers = %#v", output.ExternalEvents[0])
	}
	if output.External.Status != "ok" || !output.External.ReadOnly || !output.External.Available {
		t.Fatalf("external = %#v", output.External)
	}
	if output.External.From != "2026-12-01" || output.External.To != "2026-12-31" {
		t.Fatalf("external window = %s..%s", output.External.From, output.External.To)
	}
}

func TestTaskListKeepsTasksWhenExternalUnsupported(t *testing.T) {
	app, configPath := externalListApp(t, func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/v1/tasks":
			writeTaskListResponse(t, w)
		case "/v1/external-events":
			http.Error(w, `{"error":{"code":"NOT_FOUND","message":"not found"}}`, http.StatusNotFound)
		default:
			t.Errorf("unexpected path: %s", r.URL.Path)
		}
	})
	if err := runApp(t, app, "--config", configPath, "--json", "task", "list"); err != nil {
		t.Fatal(err)
	}
	var output struct {
		Tasks    []map[string]any `json:"tasks"`
		External struct {
			Status    string `json:"status"`
			Available bool   `json:"available"`
			Reason    string `json:"reason"`
		} `json:"external"`
	}
	if err := json.Unmarshal(app.Out.(*bytes.Buffer).Bytes(), &output); err != nil {
		t.Fatalf("output is not JSON: %v", err)
	}
	if len(output.Tasks) != 1 {
		t.Fatalf("tasks = %#v", output.Tasks)
	}
	if output.External.Status != "unsupported" || output.External.Available ||
		!strings.Contains(output.External.Reason, "不支持") {
		t.Fatalf("external = %#v", output.External)
	}
	if !strings.Contains(app.Err.(*bytes.Buffer).String(), "不支持外部日程") {
		t.Fatalf("stderr = %s", app.Err.(*bytes.Buffer).String())
	}
}

func TestTaskListSkipsExternalForOpenStatus(t *testing.T) {
	externalCalled := false
	app, configPath := externalListApp(t, func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/v1/tasks":
			writeTaskListResponse(t, w)
		case "/v1/external-events":
			externalCalled = true
			writeExternalEventsResponse(t, w)
		default:
			t.Errorf("unexpected path: %s", r.URL.Path)
		}
	})
	if err := runApp(t, app, "--config", configPath, "--json", "task", "list",
		"--status", "open"); err != nil {
		t.Fatal(err)
	}
	if externalCalled {
		t.Fatal("external events must not be fetched for status=open")
	}
	var output struct {
		ExternalEvents []map[string]any `json:"externalEvents"`
		External       struct {
			Status string `json:"status"`
		} `json:"external"`
	}
	if err := json.Unmarshal(app.Out.(*bytes.Buffer).Bytes(), &output); err != nil {
		t.Fatalf("output is not JSON: %v", err)
	}
	if len(output.ExternalEvents) != 0 || output.External.Status != "not_included" {
		t.Fatalf("external = %#v events=%#v", output.External, output.ExternalEvents)
	}
}

func TestTaskWriteRejectsExternalEventID(t *testing.T) {
	serverCalled := false
	app, configPath := externalListApp(t, func(w http.ResponseWriter, r *http.Request) {
		serverCalled = true
		t.Errorf("external event IDs must be rejected before the server call")
	})
	err := runApp(t, app, "--config", configPath, "--json", "task", "done", "external::evt_1")
	if err == nil {
		t.Fatal("expected a read-only error")
	}
	mapped := MapError(err)
	if mapped.Code != "READ_ONLY_EXTERNAL_EVENT" || mapped.ExitCode != 2 {
		t.Fatalf("mapped = %s/%d", mapped.Code, mapped.ExitCode)
	}
	if serverCalled {
		t.Fatal("server must not be called for an external event ID")
	}
}

func TestTaskListFailsWhenExternalIsUnauthorized(t *testing.T) {
	app, configPath := externalListApp(t, func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/v1/tasks":
			writeTaskListResponse(t, w)
		case "/v1/external-events":
			w.Header().Set("Content-Type", "application/json")
			w.WriteHeader(http.StatusUnauthorized)
			_, _ = w.Write([]byte(`{"error":{"code":"UNAUTHORIZED","message":"session expired"}}`))
		default:
			t.Errorf("unexpected path: %s", r.URL.Path)
		}
	})
	err := runApp(t, app, "--config", configPath, "--json", "task", "list")
	if err == nil {
		t.Fatal("expected the external calendar authorization failure to surface")
	}
	mapped := MapError(err)
	if mapped.Code != "UNAUTHORIZED" || mapped.ExitCode != 3 {
		t.Fatalf("mapped = %s/%d", mapped.Code, mapped.ExitCode)
	}
	if strings.Contains(app.Out.(*bytes.Buffer).String(), "tasks") {
		t.Fatalf("task output must not be reported as success: %s", app.Out.(*bytes.Buffer).String())
	}
}

func TestTaskTrashCommandsRejectExternalEventID(t *testing.T) {
	cases := []struct {
		name string
		args []string
	}{
		{name: "restore", args: []string{"task", "restore", "external::evt_1"}},
		{name: "purge", args: []string{"task", "purge", "external::evt_1", "--yes"}},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			serverCalled := false
			app, configPath := externalListApp(t, func(w http.ResponseWriter, r *http.Request) {
				serverCalled = true
				t.Errorf("external event IDs must be rejected before the server call")
			})
			args := append([]string{"--config", configPath, "--json"}, testCase.args...)
			err := runApp(t, app, args...)
			if err == nil {
				t.Fatal("expected a read-only error")
			}
			mapped := MapError(err)
			if mapped.Code != "READ_ONLY_EXTERNAL_EVENT" || mapped.ExitCode != 2 {
				t.Fatalf("mapped = %s/%d", mapped.Code, mapped.ExitCode)
			}
			if serverCalled {
				t.Fatal("server must not be called for an external event ID")
			}
		})
	}
}

func TestTaskListTextShowsExternalSection(t *testing.T) {
	app, configPath := externalListApp(t, func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/v1/tasks":
			writeTaskListResponse(t, w)
		case "/v1/external-events":
			writeExternalEventsResponse(t, w)
		default:
			t.Errorf("unexpected path: %s", r.URL.Path)
		}
	})
	if err := runApp(t, app, "--config", configPath, "task", "list"); err != nil {
		t.Fatal(err)
	}
	output := app.Out.(*bytes.Buffer).String()
	for _, want := range []string{"交周报", "外部日程（只读）", "飞书评审", "飞书"} {
		if !strings.Contains(output, want) {
			t.Fatalf("output missing %q: %s", want, output)
		}
	}
}

func TestTaskAddRejectsExternalParent(t *testing.T) {
	serverCalled := false
	app, configPath := externalListApp(t, func(w http.ResponseWriter, r *http.Request) {
		serverCalled = true
		t.Errorf("external event IDs must be rejected before the server call")
	})
	err := runApp(t, app, "--config", configPath, "--json", "task", "add",
		"--title", "子任务", "--parent", "external::evt_1")
	if err == nil {
		t.Fatal("expected a read-only error")
	}
	mapped := MapError(err)
	if mapped.Code != "READ_ONLY_EXTERNAL_EVENT" || mapped.ExitCode != 2 {
		t.Fatalf("mapped = %s/%d", mapped.Code, mapped.ExitCode)
	}
	if serverCalled {
		t.Fatal("server must not be called for an external parent ID")
	}
}
