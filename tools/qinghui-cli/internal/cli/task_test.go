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

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/config"
)

func testApp(t *testing.T) (*App, string) {
	t.Helper()
	app := New("0.3.0-test")
	app.In = strings.NewReader("")
	app.Out = &bytes.Buffer{}
	app.Err = &bytes.Buffer{}
	return app, filepath.Join(t.TempDir(), "config.json")
}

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
