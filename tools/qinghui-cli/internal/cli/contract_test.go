package cli

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/api"
	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/config"
)

func TestContractErrorEnvelopeAndExitCode(t *testing.T) {
	app, _ := testApp(t)
	app.Options.JSON = true
	err := &api.APIError{
		Status: http.StatusConflict, Code: "CONFLICT",
		Message: "Task version is stale", RequestID: "req_contract",
	}
	exitCode := app.PrintError(err)
	if exitCode != 5 {
		t.Fatalf("exit code = %d, want 5", exitCode)
	}
	if app.Out.(*bytes.Buffer).Len() != 0 {
		t.Fatalf("stdout must stay empty, got %q", app.Out.(*bytes.Buffer).String())
	}
	var payload struct {
		OK    bool `json:"ok"`
		Error struct {
			Code      string `json:"code"`
			Message   string `json:"message"`
			RequestID string `json:"requestId"`
		} `json:"error"`
	}
	if err := json.Unmarshal(app.Err.(*bytes.Buffer).Bytes(), &payload); err != nil {
		t.Fatalf("stderr is not JSON: %v", err)
	}
	if payload.OK || payload.Error.Code != "CONFLICT" ||
		payload.Error.RequestID != "req_contract" || payload.Error.Message == "" {
		t.Fatalf("unexpected error payload: %+v", payload)
	}
}

func TestContractExitCodeMapping(t *testing.T) {
	cases := []struct {
		name string
		err  error
		code string
		exit int
	}{
		{"unauthorized", &api.APIError{Status: 401, Code: "UNAUTHORIZED"}, "UNAUTHORIZED", 3},
		{"forbidden", &api.APIError{Status: 403, Code: "FORBIDDEN"}, "FORBIDDEN", 3},
		{"not found", &api.APIError{Status: 404, Code: "NOT_FOUND"}, "NOT_FOUND", 4},
		{"conflict", &api.APIError{Status: 409, Code: "CONFLICT"}, "CONFLICT", 5},
		{"rate limited", &api.APIError{Status: 429, Code: "RATE_LIMITED"}, "RATE_LIMITED", 6},
		{"validation", &api.APIError{Status: 400, Code: "VALIDATION"}, "VALIDATION", 8},
		{"unprocessable", &api.APIError{Status: 422, Code: "INVARIANT"}, "INVARIANT", 8},
		{"internal", &api.APIError{Status: 500, Code: "INTERNAL"}, "INTERNAL", 1},
		{"usage", NewUsageError("bad args"), "USAGE", 2},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			mapped := MapError(testCase.err)
			if mapped.Code != testCase.code || mapped.ExitCode != testCase.exit {
				t.Fatalf("mapped = %s/%d, want %s/%d",
					mapped.Code, mapped.ExitCode, testCase.code, testCase.exit)
			}
		})
	}
}

func TestContractDeleteRequiresYesBeforeNetwork(t *testing.T) {
	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: "http://127.0.0.1:1", Token: "token",
	}); err != nil {
		t.Fatal(err)
	}
	err := runApp(t, app, "--config", configPath, "--json", "task", "delete", "task_contract_123")
	if err == nil {
		t.Fatal("expected delete without --yes to fail")
	}
	mapped := MapError(err)
	if mapped.Code != "USAGE" || mapped.ExitCode != 2 {
		t.Fatalf("mapped = %s/%d, want USAGE/2", mapped.Code, mapped.ExitCode)
	}
}

func TestContractStructuredCreateSendsIdempotencyAndFields(t *testing.T) {
	var seen struct {
		key  string
		body map[string]any
	}
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost || r.URL.Path != "/v1/tasks" {
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
		seen.key = r.Header.Get("Idempotency-Key")
		if err := json.NewDecoder(r.Body).Decode(&seen.body); err != nil {
			t.Errorf("decode body: %v", err)
		}
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusCreated)
		_ = json.NewEncoder(w).Encode(map[string]any{
			"task": map[string]any{
				"id": "task_contract_123456789", "title": "交周报", "projectId": "inbox",
				"priority": "high", "pinned": false, "completed": false, "status": "open",
				"version": 1, "updatedAt": "2026-12-08T07:00:00Z",
			},
			"revision": 4, "replayed": false,
		})
	}))
	defer server.Close()

	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: server.URL, Token: "token", Timezone: "Asia/Shanghai", DeviceID: "contract-test",
	}); err != nil {
		t.Fatal(err)
	}
	err := runApp(t, app,
		"--config", configPath, "--json",
		"task", "add",
		"--title", "交周报",
		"--date", "2026-12-08",
		"--time", "15:00",
		"--project", "inbox",
		"--category", "work",
		"--priority", "high",
		"--reminder", "14:30",
		"--idempotency-key", "contract-key-1",
	)
	if err != nil {
		t.Fatal(err)
	}
	if seen.key != "contract-key-1" {
		t.Fatalf("idempotency key = %q", seen.key)
	}
	if seen.body["title"] != "交周报" || seen.body["projectId"] != "inbox" ||
		seen.body["categoryId"] != "work" || seen.body["priority"] != "high" {
		t.Fatalf("body = %#v", seen.body)
	}
	if seen.body["dueDate"] != "2026-12-08" || seen.body["dueTime"] != "15:00" {
		t.Fatalf("schedule fields = %#v", seen.body)
	}
	reminders, ok := seen.body["reminderTimes"].([]any)
	if !ok || len(reminders) != 1 || reminders[0] != "14:30" {
		t.Fatalf("reminderTimes = %#v", seen.body["reminderTimes"])
	}
	if !strings.Contains(app.Out.(*bytes.Buffer).String(), `"replayed": false`) {
		t.Fatalf("output = %s", app.Out.(*bytes.Buffer).String())
	}
}

func TestContractTaskEditSendsCurrentVersion(t *testing.T) {
	const taskID = "task_contract_123456789"
	var patched map[string]any
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/v1/tasks/"+taskID:
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{
					"id": taskID, "title": "旧标题", "projectId": "inbox",
					"priority": "none", "pinned": false, "completed": false,
					"status": "open", "version": 7, "updatedAt": "2026-12-08T07:00:00Z",
				},
				"revision": 4,
			})
		case r.Method == http.MethodPatch && r.URL.Path == "/v1/tasks/"+taskID:
			if err := json.NewDecoder(r.Body).Decode(&patched); err != nil {
				t.Errorf("decode patch: %v", err)
			}
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{
					"id": taskID, "title": "新标题", "projectId": "inbox",
					"priority": "none", "pinned": false, "completed": false,
					"status": "open", "version": 8, "updatedAt": "2026-12-08T07:01:00Z",
				},
				"revision": 5,
			})
		default:
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
			http.NotFound(w, r)
		}
	}))
	defer server.Close()

	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: server.URL, Token: "token", Timezone: "Asia/Shanghai", DeviceID: "contract-test",
	}); err != nil {
		t.Fatal(err)
	}
	err := runApp(t, app,
		"--config", configPath, "--json",
		"task", "edit", taskID, "--title", "新标题",
	)
	if err != nil {
		t.Fatal(err)
	}
	if patched["version"] != float64(7) {
		t.Fatalf("patch version = %#v, want 7", patched["version"])
	}
	if patched["title"] != "新标题" {
		t.Fatalf("patch title = %#v", patched["title"])
	}
	if !strings.Contains(app.Out.(*bytes.Buffer).String(), `"version": 8`) {
		t.Fatalf("output = %s", app.Out.(*bytes.Buffer).String())
	}
}

func TestContractCapabilityCommandsAndFlags(t *testing.T) {
	app, _ := testApp(t)
	root := NewRootCommand(app)
	cases := map[string][]string{
		"task add":              {"checklist-item", "checklist-json", "parent", "kanban-status", "sort-order", "task-timezone", "all-day"},
		"task edit":             {"checklist-item", "checklist-json", "parent", "kanban-status", "sort-order", "task-timezone", "all-day", "clear-parent", "clear-kanban-status", "clear-all-day"},
		"task restore":          {},
		"task purge":            {"yes"},
		"task batch-reschedule": {"id", "date", "time", "end-date", "end-time", "task-timezone"},
		"task batch-move":       {"id", "project"},
		"project create":        {"name", "color", "idempotency-key"},
		"project update":        {"name", "color", "archive", "unarchive"},
		"category create":       {"name", "color", "icon", "idempotency-key"},
		"category update":       {"name", "color", "icon"},
		"category delete":       {"yes"},
		"tag create":            {"project", "name", "color", "idempotency-key"},
		"tag update":            {"name", "color"},
		"tag delete":            {"yes"},
		"filter create":         {"name", "criteria-json", "idempotency-key"},
		"filter update":         {"name", "criteria-json"},
		"filter delete":         {"yes"},
	}
	for path, flags := range cases {
		parts := strings.Split(path, " ")
		cmd, _, err := root.Find(parts)
		if err != nil || cmd == nil || cmd.Name() != parts[len(parts)-1] {
			t.Fatalf("command %q not found: %v", path, err)
		}
		for _, flag := range flags {
			if cmd.Flags().Lookup(flag) == nil {
				t.Errorf("%s missing --%s", path, flag)
			}
		}
	}
}

func TestContractDestructiveCapabilityCommandsRequireYes(t *testing.T) {
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: "http://127.0.0.1:1", Token: "token",
	}); err != nil {
		t.Fatal(err)
	}
	cases := [][]string{
		{"task", "purge", "task_contract_123456"},
		{"category", "delete", "cat_contract_123"},
		{"tag", "delete", "tag_contract_123"},
		{"filter", "delete", "filter_contract_123"},
	}
	for _, args := range cases {
		t.Run(strings.Join(args, " "), func(t *testing.T) {
			app, _ := testApp(t)
			err := runApp(t, app, append([]string{"--config", configPath, "--json"}, args...)...)
			if err == nil {
				t.Fatal("expected a usage error without --yes")
			}
			mapped := MapError(err)
			if mapped.Code != "USAGE" || mapped.ExitCode != 2 {
				t.Fatalf("mapped = %s/%d", mapped.Code, mapped.ExitCode)
			}
		})
	}
}

func TestContractToolCatalog(t *testing.T) {
	path := filepath.Join("..", "..", "..", "..", "docs", "agent-tools.schema.json")
	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	var catalog struct {
		SchemaVersion         int    `json:"schemaVersion"`
		DefaultReminderPolicy string `json:"x-default-reminder-policy"`
		Tools                 []struct {
			Name        string `json:"name"`
			Approval    string `json:"approval"`
			Execution   string `json:"execution"`
			Annotations struct {
				ReadOnlyHint    bool `json:"readOnlyHint"`
				DestructiveHint bool `json:"destructiveHint"`
			} `json:"annotations"`
			Idempotency struct {
				Strategy string `json:"strategy"`
				Required bool   `json:"required"`
			} `json:"idempotency"`
			InputSchema  map[string]any `json:"inputSchema"`
			OutputSchema map[string]any `json:"outputSchema"`
		} `json:"tools"`
		Defs map[string]any `json:"$defs"`
	}
	if err := json.Unmarshal(raw, &catalog); err != nil {
		t.Fatal(err)
	}
	if catalog.SchemaVersion != 1 {
		t.Fatalf("schemaVersion = %d", catalog.SchemaVersion)
	}
	if !strings.Contains(catalog.DefaultReminderPolicy, "dueTime") {
		t.Fatal("default reminder policy must mention dueTime")
	}
	want := map[string]struct {
		approval    string
		readOnly    bool
		destructive bool
	}{
		"metadata_list": {"none", true, false},
		"task_list":     {"none", true, false},
		"task_get":      {"none", true, false},
		"task_create":   {"preview", false, false},
		"task_update":   {"diff", false, false},
		"task_complete": {"explicit", false, false},
		"task_move":     {"explicit", false, false},
		"task_delete":   {"explicit", false, true},
	}
	if len(catalog.Tools) != len(want) {
		t.Fatalf("tool count = %d, want %d", len(catalog.Tools), len(want))
	}
	seen := map[string]bool{}
	for _, tool := range catalog.Tools {
		spec, ok := want[tool.Name]
		if !ok {
			t.Fatalf("unexpected tool %q", tool.Name)
		}
		seen[tool.Name] = true
		if tool.Approval != spec.approval {
			t.Errorf("%s approval = %s, want %s", tool.Name, tool.Approval, spec.approval)
		}
		if tool.Annotations.ReadOnlyHint != spec.readOnly {
			t.Errorf("%s readOnlyHint = %v", tool.Name, tool.Annotations.ReadOnlyHint)
		}
		if tool.Annotations.DestructiveHint != spec.destructive {
			t.Errorf("%s destructiveHint = %v", tool.Name, tool.Annotations.DestructiveHint)
		}
		if tool.Execution != "local-first" {
			t.Errorf("%s execution = %s", tool.Name, tool.Execution)
		}
		if len(tool.InputSchema) == 0 || len(tool.OutputSchema) == 0 {
			t.Errorf("%s has empty input/output schema", tool.Name)
		}
		if spec.readOnly {
			if tool.Idempotency.Strategy != "read-only" || tool.Idempotency.Required {
				t.Errorf("%s idempotency = %+v", tool.Name, tool.Idempotency)
			}
		} else if tool.Idempotency.Strategy != "operationId" || !tool.Idempotency.Required {
			t.Errorf("%s idempotency = %+v", tool.Name, tool.Idempotency)
		}
	}
	for name := range want {
		if !seen[name] {
			t.Errorf("missing tool %q", name)
		}
	}
	for _, name := range []string{
		"Task", "MetadataSnapshot", "TaskCreateStructuredInput", "TaskCreateNaturalInput",
		"TaskMutationResult", "TaskDeleteResult",
	} {
		if _, ok := catalog.Defs[name]; !ok {
			t.Errorf("missing $defs.%s", name)
		}
	}
}
