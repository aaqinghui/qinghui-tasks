package httpapi

import (
	"fmt"
	"net/http"
	"reflect"
	"strings"
	"testing"
)

func projectCommand(key, name string, baseVersion int) map[string]any {
	return map[string]any{
		"name": name, "mutationId": key, "baseVersion": baseVersion,
		"updatedAt": 1790000000000, "updatedBy": "test-phone",
	}
}

func TestProjectNameChangesAndLegacyPull(t *testing.T) {
	server, closeServer := newTestAPI(t)
	defer closeServer()
	call := func(method, path string, input any, want int) map[string]any {
		t.Helper()
		status, output, raw := requestJSON(t, server.Client(), method, server.URL+path, input, nil)
		if status != want {
			t.Fatalf("%s %s returned %d, want %d: %s", method, path, status, want, raw)
		}
		return output
	}
	create := projectCommand("create-list-one", "  读书  ", 0)
	create["id"] = "list-one"
	created := call("POST", "/v1/projects", create, 201)
	first := created["project"].(map[string]any)
	if first["id"] != "list-one" || first["name"] != "读书" || first["version"] != float64(1) {
		t.Fatalf("new project = %v", first)
	}
	if tasks := call("GET", "/v1/tasks", nil, 200)["tasks"].([]any); len(tasks) != 0 {
		t.Fatal("creating an empty project created a task")
	}
	rename := projectCommand("rename-list-one", "阅读计划", 1)
	renamed := call("PATCH", "/v1/projects/list-one", rename, 200)
	second := renamed["project"].(map[string]any)
	if second["version"] != float64(2) || second["name"] != "阅读计划" || renamed["revision"].(float64) != created["revision"].(float64)+1 {
		t.Fatalf("rename = %v", renamed)
	}
	if !reflect.DeepEqual(created, call("POST", "/v1/projects", create, 201)) ||
		!reflect.DeepEqual(renamed, call("PATCH", "/v1/projects/list-one", rename, 200)) {
		t.Fatal("replaying a write did not return the original receipt")
	}
	noop := projectCommand("noop-list-one", "阅读计划", 2)
	if got := call("PATCH", "/v1/projects/list-one", noop, 200); !reflect.DeepEqual(renamed, got) {
		t.Fatalf("same-name edit changed the version or revision: %v", got)
	}
	stale := call("PATCH", "/v1/projects/list-one", projectCommand("stale-rename-one", "旧名", 1), 409)
	if !reflect.DeepEqual(stale["project"], second) || stale["error"].(map[string]any)["code"] != "CONFLICT" {
		t.Fatalf("stale response = %v", stale)
	}
	reused := call("PATCH", "/v1/projects/list-one", projectCommand("rename-list-one", "另一名称", 1), 409)
	if reused["error"].(map[string]any)["code"] != "MUTATION_REUSED" {
		t.Fatalf("reused key = %v", reused)
	}
	found := false
	for _, raw := range call("GET", "/v1/metadata", nil, 200)["projects"].([]any) {
		row := raw.(map[string]any)
		if row["id"] == first["id"] {
			found = row["name"] == second["name"] && row["version"] == second["version"] && len(row["tags"].([]any)) == 0
		}
	}
	if !found {
		t.Fatal("metadata lost the empty project or its version")
	}

	pull := func(cursor float64, projects bool, limit int) map[string]any {
		body := map[string]any{"sinceRevision": cursor, "limit": limit}
		if projects {
			body["includeProjects"] = true
		}
		return call("POST", "/v1/sync/pull", body, 200)
	}
	legacy := pull(0, false, 10)
	if len(legacy["changes"].([]any)) != 0 || legacy["nextCursor"] != fmt.Sprint(renamed["revision"]) {
		t.Fatalf("legacy empty-page cursor = %v", legacy)
	}
	// An older client can still create a task in the renamed project with its cached label.
	taskReply := call("POST", "/v1/tasks", map[string]any{"title": "一条任务", "projectId": "list-one", "projectName": "旧名称"}, 201)
	taskID := taskReply["task"].(map[string]any)["id"]
	changes := pull(0, false, 10)["changes"].([]any)
	if len(changes) != 1 || changes[0].(map[string]any)["entityId"] != taskID {
		t.Fatalf("legacy changes = %v", changes)
	}
	firstPage := pull(0, true, 1)
	change := firstPage["changes"].([]any)[0].(map[string]any)
	if change["entityType"] != "project" || change["operation"] != "upsert" || !reflect.DeepEqual(change["entity"], first) {
		t.Fatalf("create delta = %v", change)
	}
	next := pull(firstPage["revision"].(float64), true, 5)["changes"].([]any)
	if len(next) != 2 || !reflect.DeepEqual(next[0].(map[string]any)["entity"], second) || next[1].(map[string]any)["entityId"] != taskID {
		t.Fatalf("new-client changes = %v", next)
	}
}

func TestProjectWorkspaceAndValidation(t *testing.T) {
	server, closeServer := newTestAPI(t)
	defer closeServer()
	call := func(method, path string, input any, headers map[string]string, want int) map[string]any {
		t.Helper()
		status, output, raw := requestJSON(t, server.Client(), method, server.URL+path, input, headers)
		if status != want {
			t.Fatalf("%s %s returned %d, want %d: %s", method, path, status, want, raw)
		}
		return output
	}
	anonymous := map[string]string{"Authorization": ""}
	create := projectCommand("shared-project-key", "第一份清单", 0)
	create["id"] = "common-id"
	call("POST", "/v1/projects", create, anonymous, 401)
	mine := call("POST", "/v1/projects", create, nil, 201)
	registered := call("POST", "/v1/auth/register", map[string]any{
		"email": "project-test@example.com", "password": "project-test-password",
	}, anonymous, 201)
	other := map[string]string{"Authorization": "Bearer " + registered["token"].(string)}
	rename := projectCommand("foreign-project-rename", "新名字", 1)
	absent := call("PATCH", "/v1/projects/missing", rename, other, 404)
	foreign := call("PATCH", "/v1/projects/common-id", rename, other, 404)
	if absent["error"].(map[string]any)["code"] != foreign["error"].(map[string]any)["code"] ||
		absent["error"].(map[string]any)["message"] != foreign["error"].(map[string]any)["message"] {
		t.Fatalf("other-workspace response differs from absent: %v", foreign)
	}
	create["name"] = "第二份清单"
	theirs := call("POST", "/v1/projects", create, other, 201)
	if reflect.DeepEqual(mine["project"], theirs["project"]) {
		t.Fatal("two workspaces share a project receipt")
	}
	call("PATCH", "/v1/projects/inbox", rename, nil, 400)
	create["name"] = strings.Repeat("字", 121)
	call("POST", "/v1/projects", create, nil, 400)
	create["name"] = "   "
	call("POST", "/v1/projects", create, nil, 400)
	delete(rename, "baseVersion")
	call("PATCH", "/v1/projects/common-id", rename, nil, 400)
}

func TestProjectPresentationState(t *testing.T) {
	server, closeServer := newTestAPI(t)
	defer closeServer()
	call := func(method, path string, input any, want int) map[string]any {
		t.Helper()
		status, output, raw := requestJSON(t, server.Client(), method, server.URL+path, input, nil)
		if status != want {
			t.Fatalf("%s %s returned %d, want %d: %s", method, path, status, want, raw)
		}
		return output
	}

	create := projectCommand("create-state-list", "阅读", 0)
	create["id"] = "state-list"
	create["color"] = "#123456"
	created := call("POST", "/v1/projects", create, 201)
	project := created["project"].(map[string]any)
	if project["color"] != "#123456" || project["archived"] != false || project["version"] != float64(1) {
		t.Fatalf("created project state = %v", project)
	}

	update := projectCommand("update-state-list", "阅读", 1)
	update["color"] = "#654321"
	update["archived"] = true
	updated := call("PATCH", "/v1/projects/state-list", update, 200)
	project = updated["project"].(map[string]any)
	if project["color"] != "#654321" || project["archived"] != true || project["version"] != float64(2) {
		t.Fatalf("updated project state = %v", project)
	}
	if replay := call("PATCH", "/v1/projects/state-list", update, 200); !reflect.DeepEqual(updated, replay) {
		t.Fatalf("replayed project state changed: %v", replay)
	}

	legacy := projectCommand("legacy-state-noop", "阅读", 2)
	if got := call("PATCH", "/v1/projects/state-list", legacy, 200); !reflect.DeepEqual(updated, got) {
		t.Fatalf("legacy name-only write changed presentation: %v", got)
	}
	invalid := projectCommand("invalid-color", "阅读", 2)
	invalid["color"] = "blue"
	call("PATCH", "/v1/projects/state-list", invalid, 400)

	var metadataProject map[string]any
	for _, value := range call("GET", "/v1/metadata", nil, 200)["projects"].([]any) {
		row := value.(map[string]any)
		if row["id"] == "state-list" {
			metadataProject = row
			break
		}
	}
	if metadataProject == nil || metadataProject["color"] != "#654321" ||
		metadataProject["archived"] != true || metadataProject["version"] != float64(2) {
		t.Fatalf("metadata project state = %v", metadataProject)
	}

	changes := call("GET", "/v1/organizer/changes?since=0&limit=20", nil, 200)["changes"].([]any)
	found := false
	for _, value := range changes {
		entity := value.(map[string]any)["entity"].(map[string]any)
		if entity["kind"] == "project" && entity["id"] == "state-list" {
			data := entity["data"].(map[string]any)
			found = data["color"] == "#654321" && data["archived"] == true
		}
	}
	if !found {
		t.Fatalf("project organizer change missing state: %v", changes)
	}
}

func TestConcurrentProjectWrites(t *testing.T) {
	server, closeServer := newTestAPI(t)
	defer closeServer()
	t.Run("retry creation", func(group *testing.T) {
		for i := range 4 {
			group.Run(fmt.Sprint(i), func(t *testing.T) {
				t.Parallel()
				input := projectCommand("concurrent-create", "共同清单", 0)
				input["id"] = "concurrent-list"
				status, out, raw := requestJSON(t, server.Client(), "POST", server.URL+"/v1/projects", input, nil)
				if status != http.StatusCreated || out["revision"] != float64(1) {
					t.Fatalf("concurrent creation = %d %s", status, raw)
				}
			})
		}
	})
	var statuses [2]int
	t.Run("competing renames", func(group *testing.T) {
		for i := range statuses {
			group.Run(fmt.Sprint(i), func(t *testing.T) {
				t.Parallel()
				input := projectCommand(fmt.Sprintf("concurrent-rename-%d", i), fmt.Sprintf("清单 %d", i), 1)
				statuses[i], _, _ = requestJSON(t, server.Client(), "PATCH", server.URL+"/v1/projects/concurrent-list", input, nil)
			})
		}
	})
	if statuses != [2]int{200, 409} && statuses != [2]int{409, 200} {
		t.Fatalf("competing rename status codes = %v", statuses)
	}
	_, out, _ := requestJSON(t, server.Client(), "POST", server.URL+"/v1/sync/pull", map[string]any{"includeProjects": true}, nil)
	if changes := out["changes"].([]any); len(changes) != 2 || out["revision"] != float64(2) {
		t.Fatalf("duplicate or missing changes: %v", out)
	}
}
