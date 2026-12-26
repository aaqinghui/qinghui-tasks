package cli

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/config"
	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/lunar"
)

func testApp(t *testing.T) (*App, string) {
	t.Helper()
	app := New("0.3.0-test")
	app.In = strings.NewReader("")
	app.Out = &bytes.Buffer{}
	app.Err = &bytes.Buffer{}
	return app, filepath.Join(t.TempDir(), "config.json")
}

// runApp executes the full Cobra tree so tests exercise flag parsing and error mapping,
// not just the command's RunE body.
func runApp(t *testing.T, app *App, args ...string) error {
	t.Helper()
	root := NewRootCommand(app)
	root.SetOut(app.Out)
	root.SetErr(app.Err)
	root.SetArgs(args)
	return root.ExecuteContext(context.Background())
}

func TestStructuredDryRunDoesNotCallServer(t *testing.T) {
	app, configPath := testApp(t)
	configPath = filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: "http://127.0.0.1:1", Token: "token",
	}); err != nil {
		t.Fatal(err)
	}
	err := runApp(t, app,
		"--config", configPath, "--json",
		"task", "add", "--title", "预览任务", "--dry-run")
	if err != nil {
		t.Fatal(err)
	}
	output := app.Out.(*bytes.Buffer).String()
	if !strings.Contains(output, `"dryRun": true`) {
		t.Fatalf("output = %s", output)
	}
}

func TestTaskListUsesConfigAndJSONOutput(t *testing.T) {
	var requestSeen bool
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		requestSeen = true
		if r.URL.Path == "/v1/external-events" {
			w.Header().Set("Content-Type", "application/json")
			_ = json.NewEncoder(w).Encode(map[string]any{"events": []any{}, "from": "", "to": ""})
			return
		}
		if r.URL.Path != "/v1/tasks" {
			t.Errorf("path = %s", r.URL.Path)
		}
		if r.Header.Get("Authorization") != "Bearer token" {
			t.Errorf("authorization = %q", r.Header.Get("Authorization"))
		}
		if r.Header.Get("X-Qinghui-Command") != "task.list" {
			t.Errorf("command = %q", r.Header.Get("X-Qinghui-Command"))
		}
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]any{
			"tasks": []any{map[string]any{
				"id": "task_1234567890", "title": "测试任务", "status": "open",
				"completed": false, "projectId": "inbox", "version": 1,
				"dueDate": "2026-11-30", "dueTime": "10:00",
			}},
			"revision": 1,
		})
	}))
	defer server.Close()
	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: server.URL, Token: "token", Timezone: "Asia/Shanghai", DeviceID: "agent-test",
	}); err != nil {
		t.Fatal(err)
	}
	if err := runApp(t, app, "--config", configPath, "--json", "task", "list", "--limit", "10"); err != nil {
		t.Fatal(err)
	}
	if !requestSeen {
		t.Fatal("server was not called")
	}
	if !strings.Contains(app.Out.(*bytes.Buffer).String(), `"title": "测试任务"`) {
		t.Fatalf("output = %s", app.Out.(*bytes.Buffer).String())
	}
}

func TestTaskAddRepeatLunarDryRun(t *testing.T) {
	type repeatPayload struct {
		Enabled    bool   `json:"enabled"`
		Type       string `json:"type"`
		Interval   int    `json:"interval"`
		LunarMonth int    `json:"lunarMonth"`
		LunarDay   int    `json:"lunarDay"`
		LunarLeap  bool   `json:"lunarLeap"`
		EndType    string `json:"endType"`
	}
	type requestPayload struct {
		DueDate string        `json:"dueDate"`
		Repeat  repeatPayload `json:"repeat"`
	}
	type dryRunResult struct {
		Request requestPayload `json:"request"`
	}

	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: "http://127.0.0.1:1", Token: "token", Timezone: "Asia/Shanghai",
	}); err != nil {
		t.Fatal(err)
	}
	if err := runApp(t, app,
		"--config", configPath, "--json",
		"task", "add", "--title", "农历生日", "--date", "2026-12-13",
		"--repeat-lunar", "11-05", "--dry-run"); err != nil {
		t.Fatal(err)
	}
	var result dryRunResult
	if err := json.Unmarshal(app.Out.(*bytes.Buffer).Bytes(), &result); err != nil {
		t.Fatalf("output = %s: %v", app.Out.(*bytes.Buffer).String(), err)
	}
	if result.Request.DueDate != "2026-12-13" {
		t.Fatalf("dueDate = %s", result.Request.DueDate)
	}
	repeat := result.Request.Repeat
	if !repeat.Enabled || repeat.Type != "yearly_lunar" || repeat.Interval != 1 ||
		repeat.LunarMonth != 11 || repeat.LunarDay != 5 || repeat.LunarLeap || repeat.EndType != "never" {
		t.Fatalf("repeat = %+v", repeat)
	}
}

func TestTaskAddRepeatLunarAcceptsLeapAnchor(t *testing.T) {
	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: "http://127.0.0.1:1", Token: "token", Timezone: "Asia/Shanghai",
	}); err != nil {
		t.Fatal(err)
	}
	if err := runApp(t, app,
		"--config", configPath, "--json",
		"task", "add", "--title", "闰月生日", "--date", "2025-07-25",
		"--repeat-lunar", "06-01", "--dry-run"); err != nil {
		t.Fatal(err)
	}
	var result struct {
		Request struct {
			Repeat struct {
				LunarMonth int  `json:"lunarMonth"`
				LunarDay   int  `json:"lunarDay"`
				LunarLeap  bool `json:"lunarLeap"`
			} `json:"repeat"`
		} `json:"request"`
	}
	if err := json.Unmarshal(app.Out.(*bytes.Buffer).Bytes(), &result); err != nil {
		t.Fatalf("output = %s: %v", app.Out.(*bytes.Buffer).String(), err)
	}
	repeat := result.Request.Repeat
	if repeat.LunarMonth != 6 || repeat.LunarDay != 1 || !repeat.LunarLeap {
		t.Fatalf("repeat = %+v", repeat)
	}
}

func TestTaskAddRepeatLunarWithoutDateUsesNextOccurrence(t *testing.T) {
	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: "http://127.0.0.1:1", Token: "token", Timezone: "Asia/Shanghai",
	}); err != nil {
		t.Fatal(err)
	}
	if err := runApp(t, app,
		"--config", configPath, "--json",
		"task", "add", "--title", "农历生日", "--repeat-lunar", "11-05", "--dry-run"); err != nil {
		t.Fatal(err)
	}
	var result struct {
		Request struct {
			DueDate string `json:"dueDate"`
		} `json:"request"`
	}
	if err := json.Unmarshal(app.Out.(*bytes.Buffer).Bytes(), &result); err != nil {
		t.Fatal(err)
	}
	parsed, err := time.Parse("2006-01-02", result.Request.DueDate)
	if err != nil {
		t.Fatalf("dueDate = %q", result.Request.DueDate)
	}
	converted, ok := lunar.SolarToLunar(parsed)
	if !ok || converted.Month != 11 || converted.Day != 5 || converted.IsLeapMonth {
		t.Fatalf("dueDate %s converts to %+v", result.Request.DueDate, converted)
	}
}

func TestTaskAddRepeatLunarRejectsMismatchedDate(t *testing.T) {
	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	err := runApp(t, app,
		"--config", configPath,
		"task", "add", "--title", "农历生日", "--date", "2026-12-13",
		"--repeat-lunar", "11-06", "--dry-run")
	if err == nil {
		t.Fatal("expected mismatched date error")
	}
	if !strings.Contains(err.Error(), "不一致") {
		t.Fatalf("error = %v", err)
	}
}

func TestTaskEditRepeatLunarKeepsExistingDate(t *testing.T) {
	var patch map[string]any
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch r.Method {
		case http.MethodGet:
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{
					"id": "task_123456789012", "title": "农历生日", "projectId": "inbox",
					"status": "open", "version": 1, "dueDate": "2026-12-13",
				},
			})
		case http.MethodPatch:
			_ = json.NewDecoder(r.Body).Decode(&patch)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{
					"id": "task_123456789012", "title": "农历生日", "projectId": "inbox",
					"status": "open", "version": 2, "dueDate": "2026-12-13",
				},
			})
		default:
			t.Errorf("unexpected method %s", r.Method)
		}
	}))
	defer server.Close()

	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: server.URL, Token: "token", Timezone: "Asia/Shanghai",
	}); err != nil {
		t.Fatal(err)
	}
	if err := runApp(t, app,
		"--config", configPath, "--json",
		"task", "edit", "task_123456789012", "--repeat-lunar", "11-05"); err != nil {
		t.Fatal(err)
	}
	if _, changed := patch["dueDate"]; changed {
		t.Fatalf("dueDate should stay unchanged: %+v", patch)
	}
	repeat, ok := patch["repeat"].(map[string]any)
	if !ok {
		t.Fatalf("repeat = %+v", patch["repeat"])
	}
	if repeat["type"] != "yearly_lunar" || repeat["lunarMonth"] != float64(11) || repeat["lunarDay"] != float64(5) {
		t.Fatalf("repeat = %+v", repeat)
	}
}

func TestTaskEditDateSyncsLunarRepeatAnchor(t *testing.T) {
	var patch map[string]any
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch r.Method {
		case http.MethodGet:
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{
					"id": "task_123456789012", "title": "农历生日", "projectId": "inbox",
					"status": "open", "version": 1, "dueDate": "2026-12-13",
					"repeat": map[string]any{
						"enabled": true, "type": "yearly_lunar", "interval": 1,
						"lunarMonth": 11, "lunarDay": 5, "lunarLeap": false, "endType": "never",
					},
				},
			})
		case http.MethodPatch:
			_ = json.NewDecoder(r.Body).Decode(&patch)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{
					"id": "task_123456789012", "title": "农历生日", "projectId": "inbox",
					"status": "open", "version": 2, "dueDate": "2026-12-20",
				},
			})
		default:
			t.Errorf("unexpected method %s", r.Method)
		}
	}))
	defer server.Close()

	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: server.URL, Token: "token", Timezone: "Asia/Shanghai",
	}); err != nil {
		t.Fatal(err)
	}
	if err := runApp(t, app,
		"--config", configPath, "--json",
		"task", "edit", "task_123456789012", "--date", "2026-12-20"); err != nil {
		t.Fatal(err)
	}
	if patch["dueDate"] != "2026-12-20" {
		t.Fatalf("dueDate = %+v", patch["dueDate"])
	}
	repeat, ok := patch["repeat"].(map[string]any)
	if !ok || repeat["lunarDay"] != float64(12) {
		t.Fatalf("repeat = %+v", patch["repeat"])
	}
}

func TestTaskEditClearDateRejectsLunarRepeat(t *testing.T) {
	patchSeen := false
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		if r.Method == http.MethodPatch {
			patchSeen = true
			return
		}
		_ = json.NewEncoder(w).Encode(map[string]any{
			"task": map[string]any{
				"id": "task_123456789012", "title": "农历生日", "projectId": "inbox",
				"status": "open", "version": 1, "dueDate": "2026-12-13",
				"repeat": map[string]any{
					"enabled": true, "type": "yearly_lunar", "interval": 1,
					"lunarMonth": 11, "lunarDay": 5, "endType": "never",
				},
			},
		})
	}))
	defer server.Close()

	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: server.URL, Token: "token", Timezone: "Asia/Shanghai",
	}); err != nil {
		t.Fatal(err)
	}
	err := runApp(t, app,
		"--config", configPath,
		"task", "edit", "task_123456789012", "--clear-date")
	if err == nil || !strings.Contains(err.Error(), "农历重复") {
		t.Fatalf("error = %v", err)
	}
	if patchSeen {
		t.Fatal("clear-date should be rejected before patching")
	}
}

func TestTaskEditRepeatLunarValidatesProvidedDate(t *testing.T) {
	patchSeen := false
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		if r.Method == http.MethodPatch {
			patchSeen = true
			return
		}
		_ = json.NewEncoder(w).Encode(map[string]any{
			"task": map[string]any{
				"id": "task_123456789012", "title": "农历生日", "projectId": "inbox",
				"status": "open", "version": 1, "dueDate": "2026-12-13",
			},
		})
	}))
	defer server.Close()

	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: server.URL, Token: "token", Timezone: "Asia/Shanghai",
	}); err != nil {
		t.Fatal(err)
	}
	err := runApp(t, app,
		"--config", configPath,
		"task", "edit", "task_123456789012", "--date", "2026-12-13", "--repeat-lunar", "11-06")
	if err == nil {
		t.Fatal("expected mismatched date error")
	}
	if patchSeen {
		t.Fatal("mismatched lunar date should not reach the server")
	}
}

func TestTokenOriginMismatchIsRejectedBeforeRequest(t *testing.T) {
	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: "https://server-a.example.com", Token: "token",
	}); err != nil {
		t.Fatal(err)
	}
	err := runApp(t, app, "--config", configPath, "--server", "https://server-b.example.com", "task", "list")
	if err == nil {
		t.Fatal("expected origin mismatch")
	}
	mapped := MapError(err)
	if mapped.Code != "TOKEN_ORIGIN_MISMATCH" {
		t.Fatalf("code = %s, err = %v", mapped.Code, err)
	}
}

func TestTaskAddRejectsMixedModes(t *testing.T) {
	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := runApp(t, app, "--config", configPath, "task", "add", "明天开会", "--project", "work"); err == nil {
		t.Fatal("expected mixed-mode validation error")
	}
}

func TestConfigFileMode(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(path, config.File{BaseURL: "https://tasks.example.com"}); err != nil {
		t.Fatal(err)
	}
	info, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	if info.Mode().Perm() != 0o600 {
		t.Fatalf("mode = %o", info.Mode().Perm())
	}
}
