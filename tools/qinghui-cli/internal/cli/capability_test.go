package cli

import (
	"bytes"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/url"
	"path/filepath"
	"strings"
	"testing"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/config"
)

func capabilityApp(t *testing.T, handler http.HandlerFunc) (*App, string) {
	t.Helper()
	server := httptest.NewServer(handler)
	t.Cleanup(server.Close)
	app, _ := testApp(t)
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{
		BaseURL: server.URL, Token: "token", Timezone: "Asia/Shanghai", DeviceID: "capability-test",
	}); err != nil {
		t.Fatal(err)
	}
	return app, configPath
}

func TestTaskAddSendsExtendedFields(t *testing.T) {
	var body map[string]any
	app, configPath := capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost || r.URL.Path != "/v1/tasks" {
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
		if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
			t.Errorf("decode body: %v", err)
		}
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusCreated)
		_ = json.NewEncoder(w).Encode(map[string]any{
			"task":     map[string]any{"id": "task_ext_1234567890", "title": "字段", "projectId": "inbox", "version": 1},
			"revision": 1,
		})
	})
	err := runApp(t, app, "--config", configPath, "--json", "task", "add",
		"--title", "字段",
		"--checklist-item", "准备材料",
		"--checklist-item", "发送邮件",
		"--parent", "task_parent_1234567890",
		"--kanban-status", "doing",
		"--sort-order", "1024",
		"--task-timezone", "Asia/Tokyo",
		"--all-day",
	)
	if err != nil {
		t.Fatal(err)
	}
	items, ok := body["checklistItems"].([]any)
	if !ok || len(items) != 2 {
		t.Fatalf("checklistItems = %#v", body["checklistItems"])
	}
	first := items[0].(map[string]any)
	if first["title"] != "准备材料" || first["completed"] != false {
		t.Fatalf("first checklist item = %#v", first)
	}
	if body["parentId"] != "task_parent_1234567890" || body["kanbanColumnId"] != "doing" ||
		body["sortOrder"] != float64(1024) || body["timezone"] != "Asia/Tokyo" || body["allDay"] != true {
		t.Fatalf("body = %#v", body)
	}
}

func TestTaskAddAcceptsChecklistJSON(t *testing.T) {
	var body map[string]any
	app, configPath := capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		_ = json.NewDecoder(r.Body).Decode(&body)
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusCreated)
		_ = json.NewEncoder(w).Encode(map[string]any{
			"task":     map[string]any{"id": "task_json_1234567890", "title": "清单", "projectId": "inbox", "version": 1},
			"revision": 1,
		})
	})
	err := runApp(t, app, "--config", configPath, "--json", "task", "add",
		"--title", "清单",
		"--checklist-json", `[{"id":"check_1","title":"已完成项","completed":true,"sortOrder":2}]`,
	)
	if err != nil {
		t.Fatal(err)
	}
	items := body["checklistItems"].([]any)
	item := items[0].(map[string]any)
	if item["id"] != "check_1" || item["title"] != "已完成项" || item["completed"] != true {
		t.Fatalf("checklist item = %#v", item)
	}
}

func TestTaskEditClearsExtendedFields(t *testing.T) {
	const taskID = "task_ext_1234567890"
	var patch map[string]any
	app, configPath := capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/v1/tasks/"+taskID:
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{
					"id": taskID, "title": "旧任务", "projectId": "inbox",
					"status": "open", "version": 7,
				},
				"revision": 4,
			})
		case r.Method == http.MethodPatch && r.URL.Path == "/v1/tasks/"+taskID:
			_ = json.NewDecoder(r.Body).Decode(&patch)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{
					"id": taskID, "title": "旧任务", "projectId": "inbox",
					"status": "open", "version": 8,
				},
				"revision": 5,
			})
		default:
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
	})
	err := runApp(t, app, "--config", configPath, "--json", "task", "edit", taskID,
		"--clear-parent", "--clear-kanban-status", "--clear-all-day")
	if err != nil {
		t.Fatal(err)
	}
	if patch["version"] != float64(7) {
		t.Fatalf("version = %#v", patch["version"])
	}
	if value, ok := patch["parentId"]; !ok || value != nil {
		t.Fatalf("parentId = %#v, present=%v", value, ok)
	}
	if value, ok := patch["kanbanColumnId"]; !ok || value != nil {
		t.Fatalf("kanbanColumnId = %#v, present=%v", value, ok)
	}
	if patch["allDay"] != false {
		t.Fatalf("allDay = %#v", patch["allDay"])
	}
}

func TestTaskExtendedFieldValidation(t *testing.T) {
	configPath := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configPath, config.File{BaseURL: "http://127.0.0.1:1", Token: "token"}); err != nil {
		t.Fatal(err)
	}
	cases := []struct {
		name string
		args []string
	}{
		{"invalid timezone", []string{"task", "add", "--title", "x", "--task-timezone", "Not/AZone"}},
		{"negative sort order", []string{"task", "add", "--title", "x", "--sort-order=-1"}},
		{"checklist json object", []string{"task", "add", "--title", "x", "--checklist-json", "{}"}},
		{"mixed checklist flags", []string{"task", "add", "--title", "x", "--checklist-item", "a", "--checklist-json", "[]"}},
		{"empty checklist title", []string{"task", "add", "--title", "x", "--checklist-item", " "}},
		{"clear and set all-day", []string{"task", "edit", "task_contract_123456", "--all-day", "--clear-all-day"}},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			app, _ := testApp(t)
			err := runApp(t, app, append([]string{"--config", configPath}, testCase.args...)...)
			if err == nil {
				t.Fatal("expected a usage error")
			}
			if mapped := MapError(err); mapped.Code != "USAGE" || mapped.ExitCode != 2 {
				t.Fatalf("mapped = %s/%d", mapped.Code, mapped.ExitCode)
			}
		})
	}
}

func TestTaskListDeletedUsesServerFilter(t *testing.T) {
	var query url.Values
	app, configPath := capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		query = r.URL.Query()
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]any{
			"tasks": []any{map[string]any{
				"id": "task_deleted_1234567890", "title": "已删除任务", "status": "open",
				"completed": false, "projectId": "inbox", "version": 2,
				"deletedAt": "2026-12-09T08:00:00Z",
			}},
			"revision": 3,
		})
	})
	if err := runApp(t, app, "--config", configPath, "--json", "task", "list", "--status", "deleted"); err != nil {
		t.Fatal(err)
	}
	if query.Get("deleted") != "true" {
		t.Fatalf("query = %v", query)
	}
	if !strings.Contains(app.Out.(*bytes.Buffer).String(), `"deletedAt": "2026-12-09T08:00:00Z"`) {
		t.Fatalf("output = %s", app.Out.(*bytes.Buffer).String())
	}
}

func TestTaskRestoreCommand(t *testing.T) {
	const taskID = "task_trash_1234567890"
	var restoreBody map[string]any
	app, configPath := capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/v1/tasks/"+taskID:
			if r.URL.Query().Get("includeDeleted") != "true" {
				t.Errorf("includeDeleted = %q", r.URL.Query().Get("includeDeleted"))
			}
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{
					"id": taskID, "title": "回收站任务", "projectId": "inbox",
					"status": "open", "version": 3, "deletedAt": "2026-12-09T08:00:00Z",
				},
			})
		case r.Method == http.MethodPost && r.URL.Path == "/v1/tasks/"+taskID+"/restore":
			_ = json.NewDecoder(r.Body).Decode(&restoreBody)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{
					"id": taskID, "title": "回收站任务", "projectId": "inbox",
					"status": "open", "version": 4,
				},
				"revision": 6,
			})
		default:
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
	})
	if err := runApp(t, app, "--config", configPath, "--json", "task", "restore", taskID); err != nil {
		t.Fatal(err)
	}
	if restoreBody["version"] != float64(3) {
		t.Fatalf("restore body = %#v", restoreBody)
	}
	if !strings.Contains(app.Out.(*bytes.Buffer).String(), `"version": 4`) {
		t.Fatalf("output = %s", app.Out.(*bytes.Buffer).String())
	}
}

func TestTaskPurgeCommand(t *testing.T) {
	const taskID = "task_purge_1234567890"
	var purgeBody map[string]any
	app, configPath := capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/v1/tasks/"+taskID:
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{
					"id": taskID, "title": "待清除", "projectId": "inbox",
					"status": "open", "version": 4, "deletedAt": "2026-12-09T08:00:00Z",
				},
			})
		case r.Method == http.MethodPost && r.URL.Path == "/v1/tasks/"+taskID+"/purge":
			_ = json.NewDecoder(r.Body).Decode(&purgeBody)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{
					"id": taskID, "title": "待清除", "projectId": "inbox", "status": "open",
					"version": 5, "deletedAt": "2026-12-09T08:00:00Z", "purgedAt": "2026-12-09T09:00:00Z",
				},
				"revision": 7,
			})
		default:
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
	})
	if err := runApp(t, app, "--config", configPath, "--json", "task", "purge", taskID, "--yes"); err != nil {
		t.Fatal(err)
	}
	if purgeBody["version"] != float64(4) {
		t.Fatalf("purge body = %#v", purgeBody)
	}
	if !strings.Contains(app.Out.(*bytes.Buffer).String(), `"purgedAt": "2026-12-09T09:00:00Z"`) {
		t.Fatalf("output = %s", app.Out.(*bytes.Buffer).String())
	}
}

func TestTaskBatchRescheduleReportsPartialFailure(t *testing.T) {
	const firstID = "task_batch_1111111111"
	const secondID = "task_batch_2222222222"
	var firstPatch map[string]any
	app, configPath := capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/v1/tasks/"+firstID:
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{"id": firstID, "title": "任务一", "projectId": "inbox", "status": "open", "version": 1},
			})
		case r.Method == http.MethodGet && r.URL.Path == "/v1/tasks/"+secondID:
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{"id": secondID, "title": "任务二", "projectId": "inbox", "status": "open", "version": 2},
			})
		case r.Method == http.MethodPatch && r.URL.Path == "/v1/tasks/"+firstID:
			_ = json.NewDecoder(r.Body).Decode(&firstPatch)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{"id": firstID, "title": "任务一", "projectId": "inbox", "status": "open", "version": 2, "dueDate": "2026-12-10"},
			})
		case r.Method == http.MethodPatch && r.URL.Path == "/v1/tasks/"+secondID:
			w.WriteHeader(http.StatusConflict)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"error": map[string]any{"code": "CONFLICT", "message": "Task version is stale"},
			})
		default:
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
	})
	err := runApp(t, app, "--config", configPath, "--json", "task", "batch-reschedule",
		"--id", firstID, "--id", secondID, "--date", "2026-12-10", "--time", "09:00")
	if err == nil {
		t.Fatal("expected a batch failure")
	}
	if mapped := MapError(err); mapped.ExitCode != 5 {
		t.Fatalf("exit = %d", mapped.ExitCode)
	}
	if firstPatch["dueDate"] != "2026-12-10" || firstPatch["dueTime"] != "09:00" || firstPatch["version"] != float64(1) {
		t.Fatalf("patch = %#v", firstPatch)
	}
	var result struct {
		Updated []struct {
			TaskID  string `json:"taskId"`
			Version int64  `json:"version"`
		} `json:"updated"`
		Failed []struct {
			TaskID string `json:"taskId"`
			Code   string `json:"code"`
		} `json:"failed"`
	}
	if err := json.Unmarshal(app.Out.(*bytes.Buffer).Bytes(), &result); err != nil {
		t.Fatalf("output = %s: %v", app.Out.(*bytes.Buffer).String(), err)
	}
	if len(result.Updated) != 1 || result.Updated[0].TaskID != firstID || result.Updated[0].Version != 2 {
		t.Fatalf("updated = %#v", result.Updated)
	}
	if len(result.Failed) != 1 || result.Failed[0].TaskID != secondID || result.Failed[0].Code != "CONFLICT" {
		t.Fatalf("failed = %#v", result.Failed)
	}
}

func TestTaskBatchMoveReportsPartialFailure(t *testing.T) {
	const firstID = "task_batch_move_111111"
	const secondID = "task_batch_move_222222"
	app, configPath := capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/v1/tasks/"+firstID:
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{"id": firstID, "title": "任务一", "projectId": "inbox", "status": "open", "version": 1},
			})
		case r.Method == http.MethodGet && r.URL.Path == "/v1/tasks/"+secondID:
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{"id": secondID, "title": "任务二", "projectId": "inbox", "status": "open", "version": 1},
			})
		case r.Method == http.MethodPost && r.URL.Path == "/v1/tasks/"+firstID+"/move":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"task": map[string]any{"id": firstID, "title": "任务一", "projectId": "work", "status": "open", "version": 2},
			})
		case r.Method == http.MethodPost && r.URL.Path == "/v1/tasks/"+secondID+"/move":
			w.WriteHeader(http.StatusNotFound)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"error": map[string]any{"code": "NOT_FOUND", "message": "Task not found"},
			})
		default:
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
	})
	err := runApp(t, app, "--config", configPath, "--json", "task", "batch-move",
		"--id", firstID, "--id", secondID, "--project", "work")
	if err == nil {
		t.Fatal("expected a batch failure")
	}
	if mapped := MapError(err); mapped.ExitCode != 4 {
		t.Fatalf("exit = %d", mapped.ExitCode)
	}
	if !strings.Contains(app.Out.(*bytes.Buffer).String(), `"code": "NOT_FOUND"`) {
		t.Fatalf("output = %s", app.Out.(*bytes.Buffer).String())
	}
}

func TestProjectWriteCommands(t *testing.T) {
	var createBody, updateBody map[string]any
	app, configPath := capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch {
		case r.Method == http.MethodPost && r.URL.Path == "/v1/projects":
			_ = json.NewDecoder(r.Body).Decode(&createBody)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"revision": 1,
				"project": map[string]any{
					"id": createBody["id"], "name": createBody["name"], "color": createBody["color"],
					"archived": false, "version": 1, "modifiedAt": 1,
				},
			})
		case r.Method == http.MethodGet && r.URL.Path == "/v1/metadata":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"projects": []any{map[string]any{
					"id": "proj_existing", "name": "旧清单", "color": "#111111",
					"archived": false, "version": 2, "tags": []any{},
				}},
				"categories": []any{}, "filters": []any{},
			})
		case r.Method == http.MethodPatch && r.URL.Path == "/v1/projects/proj_existing":
			_ = json.NewDecoder(r.Body).Decode(&updateBody)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"revision": 3,
				"project": map[string]any{
					"id": "proj_existing", "name": updateBody["name"], "color": updateBody["color"],
					"archived": updateBody["archived"], "version": 3, "modifiedAt": 2,
				},
			})
		default:
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
	})
	if err := runApp(t, app, "--config", configPath, "--json", "project", "create",
		"--name", "读书", "--color", "#123456"); err != nil {
		t.Fatal(err)
	}
	if createBody["name"] != "读书" || createBody["color"] != "#123456" || createBody["baseVersion"] != float64(0) {
		t.Fatalf("create body = %#v", createBody)
	}
	if createBody["id"] == "" || createBody["mutationId"] == "" {
		t.Fatalf("create body missing ids = %#v", createBody)
	}

	app, configPath = capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/v1/metadata":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"projects": []any{map[string]any{
					"id": "proj_existing", "name": "旧清单", "color": "#111111",
					"archived": false, "version": 2, "tags": []any{},
				}},
				"categories": []any{}, "filters": []any{},
			})
		case r.Method == http.MethodPatch && r.URL.Path == "/v1/projects/proj_existing":
			_ = json.NewDecoder(r.Body).Decode(&updateBody)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"revision": 3,
				"project": map[string]any{
					"id": "proj_existing", "name": updateBody["name"], "color": updateBody["color"],
					"archived": updateBody["archived"], "version": 3, "modifiedAt": 2,
				},
			})
		default:
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
	})
	if err := runApp(t, app, "--config", configPath, "--json", "project", "update", "proj_existing", "--archive"); err != nil {
		t.Fatal(err)
	}
	if updateBody["baseVersion"] != float64(2) || updateBody["name"] != "旧清单" ||
		updateBody["color"] != "#111111" || updateBody["archived"] != true {
		t.Fatalf("update body = %#v", updateBody)
	}
}

func TestCategoryWriteCommands(t *testing.T) {
	var createBody, deleteBody map[string]any
	app, configPath := capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch {
		case r.Method == http.MethodPut && strings.HasPrefix(r.URL.Path, "/v1/organizer/category/"):
			var body map[string]any
			_ = json.NewDecoder(r.Body).Decode(&body)
			data := body["data"].(map[string]any)
			if data["deleted"] == true {
				deleteBody = body
			} else {
				createBody = body
			}
			_ = json.NewEncoder(w).Encode(map[string]any{
				"revision": 1,
				"entity": map[string]any{
					"kind": "category", "id": strings.TrimPrefix(r.URL.Path, "/v1/organizer/category/"),
					"version": 1, "modifiedAt": 1, "data": data,
				},
			})
		case r.Method == http.MethodGet && r.URL.Path == "/v1/metadata":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"projects": []any{}, "filters": []any{},
				"categories": []any{map[string]any{
					"id": "cat_existing", "name": "旧分类", "color": "#123456", "icon": "📖", "version": 2,
				}},
			})
		default:
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
	})
	if err := runApp(t, app, "--config", configPath, "--json", "category", "create",
		"--name", "新分类", "--color", "#654321", "--icon", "📚"); err != nil {
		t.Fatal(err)
	}
	createData := createBody["data"].(map[string]any)
	if createBody["baseVersion"] != float64(0) || createData["name"] != "新分类" ||
		createData["color"] != "#654321" || createData["icon"] != "📚" || createData["deleted"] != false {
		t.Fatalf("create body = %#v", createBody)
	}

	app, configPath = capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/v1/metadata":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"projects": []any{}, "filters": []any{},
				"categories": []any{map[string]any{
					"id": "cat_existing", "name": "旧分类", "color": "#123456", "icon": "📖", "version": 2,
				}},
			})
		case r.Method == http.MethodPut && r.URL.Path == "/v1/organizer/category/cat_existing":
			_ = json.NewDecoder(r.Body).Decode(&deleteBody)
			data := deleteBody["data"].(map[string]any)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"revision": 3,
				"entity": map[string]any{
					"kind": "category", "id": "cat_existing", "version": 3, "modifiedAt": 2, "data": data,
				},
			})
		default:
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
	})
	if err := runApp(t, app, "--config", configPath, "--json", "category", "delete", "cat_existing", "--yes"); err != nil {
		t.Fatal(err)
	}
	if deleteBody["baseVersion"] != float64(2) || deleteBody["data"].(map[string]any)["deleted"] != true {
		t.Fatalf("delete body = %#v", deleteBody)
	}
}

func TestTagWriteCommands(t *testing.T) {
	var createBody, updateBody map[string]any
	app, configPath := capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch {
		case r.Method == http.MethodPut && strings.HasPrefix(r.URL.Path, "/v1/organizer/tag/"):
			var body map[string]any
			_ = json.NewDecoder(r.Body).Decode(&body)
			if body["baseVersion"] == float64(0) {
				createBody = body
			} else {
				updateBody = body
			}
			_ = json.NewEncoder(w).Encode(map[string]any{
				"revision": 1,
				"entity": map[string]any{
					"kind": "tag", "id": strings.TrimPrefix(r.URL.Path, "/v1/organizer/tag/"),
					"version": 1, "modifiedAt": 1, "data": body["data"],
				},
			})
		case r.Method == http.MethodGet && r.URL.Path == "/v1/metadata":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"categories": []any{}, "filters": []any{},
				"projects": []any{map[string]any{
					"id": "inbox", "name": "收集箱", "tags": []any{map[string]any{
						"id": "tag_existing", "name": "旧标签", "color": "#111111", "version": 3,
					}},
				}},
			})
		default:
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
	})
	if err := runApp(t, app, "--config", configPath, "--json", "tag", "create",
		"--project", "inbox", "--name", "发票", "--color", "#123456"); err != nil {
		t.Fatal(err)
	}
	createData := createBody["data"].(map[string]any)
	if createBody["baseVersion"] != float64(0) || createData["projectId"] != "inbox" ||
		createData["name"] != "发票" || createData["color"] != "#123456" {
		t.Fatalf("create body = %#v", createBody)
	}

	app, configPath = capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/v1/metadata":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"categories": []any{}, "filters": []any{},
				"projects": []any{map[string]any{
					"id": "inbox", "name": "收集箱", "tags": []any{map[string]any{
						"id": "tag_existing", "name": "旧标签", "color": "#111111", "version": 3,
					}},
				}},
			})
		case r.Method == http.MethodPut && r.URL.Path == "/v1/organizer/tag/tag_existing":
			_ = json.NewDecoder(r.Body).Decode(&updateBody)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"revision": 4,
				"entity": map[string]any{
					"kind": "tag", "id": "tag_existing", "version": 4, "modifiedAt": 3, "data": updateBody["data"],
				},
			})
		default:
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
	})
	if err := runApp(t, app, "--config", configPath, "--json", "tag", "update", "tag_existing", "--name", "报销"); err != nil {
		t.Fatal(err)
	}
	updateData := updateBody["data"].(map[string]any)
	if updateBody["baseVersion"] != float64(3) || updateData["projectId"] != "inbox" ||
		updateData["name"] != "报销" || updateData["color"] != "#111111" {
		t.Fatalf("update body = %#v", updateBody)
	}
}

func TestFilterWriteCommands(t *testing.T) {
	var createBody, updateBody map[string]any
	app, configPath := capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch {
		case r.Method == http.MethodPost && r.URL.Path == "/v1/filters/sync":
			var body map[string]any
			_ = json.NewDecoder(r.Body).Decode(&body)
			items := body["filters"].([]any)
			item := items[0].(map[string]any)
			if item["version"] == float64(1) {
				createBody = item
			} else {
				updateBody = item
			}
			_ = json.NewEncoder(w).Encode(map[string]any{
				"revision": 1, "filters": []any{item},
			})
		case r.Method == http.MethodGet && r.URL.Path == "/v1/metadata":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"projects": []any{}, "categories": []any{},
				"filters": []any{map[string]any{
					"id": "filter_existing", "name": "旧筛选", "criteria": map[string]any{"priority": "high"},
					"version": 2, "updatedAt": 1,
				}},
			})
		default:
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
	})
	if err := runApp(t, app, "--config", configPath, "--json", "filter", "create",
		"--name", "新筛选", "--criteria-json", `{"tag":"work"}`); err != nil {
		t.Fatal(err)
	}
	if createBody["name"] != "新筛选" || createBody["version"] != float64(1) ||
		createBody["criteria"].(map[string]any)["tag"] != "work" {
		t.Fatalf("create item = %#v", createBody)
	}

	app, configPath = capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/v1/metadata":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"projects": []any{}, "categories": []any{},
				"filters": []any{map[string]any{
					"id": "filter_existing", "name": "旧筛选", "criteria": map[string]any{"priority": "high"},
					"version": 2, "updatedAt": 1,
				}},
			})
		case r.Method == http.MethodPost && r.URL.Path == "/v1/filters/sync":
			var body map[string]any
			_ = json.NewDecoder(r.Body).Decode(&body)
			updateBody = body["filters"].([]any)[0].(map[string]any)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"revision": 2, "filters": []any{updateBody},
			})
		default:
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
	})
	if err := runApp(t, app, "--config", configPath, "--json", "filter", "update", "filter_existing", "--name", "新名"); err != nil {
		t.Fatal(err)
	}
	if updateBody["id"] != "filter_existing" || updateBody["name"] != "新名" ||
		updateBody["version"] != float64(2) ||
		updateBody["criteria"].(map[string]any)["priority"] != "high" {
		t.Fatalf("update item = %#v", updateBody)
	}
}

func TestMetadataDeleteConflictExitCode(t *testing.T) {
	app, configPath := capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/v1/metadata":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"projects": []any{}, "filters": []any{},
				"categories": []any{map[string]any{
					"id": "cat_in_use", "name": "在用分类", "color": "#123456", "icon": "", "version": 1,
				}},
			})
		case r.Method == http.MethodPut:
			w.WriteHeader(http.StatusConflict)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"error": map[string]any{"code": "CATEGORY_IN_USE", "message": "Category still has tasks"},
			})
		default:
			t.Errorf("unexpected request: %s %s", r.Method, r.URL.Path)
		}
	})
	err := runApp(t, app, "--config", configPath, "--json", "category", "delete", "cat_in_use", "--yes")
	if err == nil {
		t.Fatal("expected a conflict")
	}
	if mapped := MapError(err); mapped.ExitCode != 5 {
		t.Fatalf("exit = %d", mapped.ExitCode)
	}
}

func TestMetadataCreateIdempotencyKeyReusesIdentity(t *testing.T) {
	var identities [][2]string
	app, configPath := capabilityApp(t, func(w http.ResponseWriter, r *http.Request) {
		var body map[string]any
		if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
			t.Errorf("decode body: %v", err)
		}
		identities = append(identities, [2]string{
			fmt.Sprint(body["id"]), fmt.Sprint(body["mutationId"]),
		})
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusCreated)
		_ = json.NewEncoder(w).Encode(map[string]any{
			"project":  map[string]any{"id": body["id"], "name": body["name"], "version": 1},
			"revision": 1,
		})
	})
	for range 2 {
		if err := runApp(t, app, "--config", configPath, "--json", "project", "create",
			"--name", "工作", "--idempotency-key", "retry-project-1"); err != nil {
			t.Fatal(err)
		}
	}
	if len(identities) != 2 {
		t.Fatalf("requests = %d, want 2", len(identities))
	}
	if identities[0] != identities[1] {
		t.Fatalf("retry identity = %v, want %v", identities[1], identities[0])
	}
	if !strings.HasPrefix(identities[0][0], "proj_") || !strings.HasPrefix(identities[0][1], "proj_") {
		t.Fatalf("identity = %v", identities[0])
	}
	if err := runApp(t, app, "--config", configPath, "--json", "project", "create",
		"--name", "工作", "--idempotency-key", "retry-project-2"); err != nil {
		t.Fatal(err)
	}
	if identities[2] == identities[0] {
		t.Fatalf("different keys produced the same identity: %v", identities[2])
	}
}
