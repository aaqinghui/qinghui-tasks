package httpapi

import (
	"net/http"
	"testing"
)

func TestTaskRestoreAndPurgeEndpoints(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()
	call := func(method, path string, input any, want int) map[string]any {
		t.Helper()
		status, output, raw := requestJSON(t, client, method, server.URL+path, input, nil)
		if status != want {
			t.Fatalf("%s %s = %d, want %d: %.1500s", method, path, status, want, raw)
		}
		return output
	}
	taskOf := func(response map[string]any) map[string]any {
		return response["task"].(map[string]any)
	}

	created := call(http.MethodPost, "/v1/tasks", map[string]any{"title": "回收站任务"}, http.StatusCreated)
	id := taskOf(created)["id"].(string)
	call(http.MethodDelete, "/v1/tasks/"+id+"?version=1", nil, http.StatusNoContent)

	deletedList := call(http.MethodGet, "/v1/tasks?deleted=true", nil, http.StatusOK)
	deletedTasks := arr(deletedList, "tasks")
	if len(deletedTasks) != 1 || deletedTasks[0].(map[string]any)["deletedAt"] == nil {
		t.Fatalf("deleted list = %v", deletedList)
	}
	call(http.MethodGet, "/v1/tasks/"+id, nil, http.StatusNotFound)
	detail := call(http.MethodGet, "/v1/tasks/"+id+"?includeDeleted=true", nil, http.StatusOK)
	if taskOf(detail)["deletedAt"] == nil {
		t.Fatalf("detail = %v", detail)
	}
	call(http.MethodPost, "/v1/tasks/"+id+"/restore", map[string]any{"version": 1}, http.StatusConflict)

	restored := call(http.MethodPost, "/v1/tasks/"+id+"/restore", map[string]any{"version": 2}, http.StatusOK)
	if taskOf(restored)["deletedAt"] != nil || taskOf(restored)["version"] != float64(3) {
		t.Fatalf("restore = %v", restored)
	}
	replay := call(http.MethodPost, "/v1/tasks/"+id+"/restore", map[string]any{"version": 3}, http.StatusOK)
	if taskOf(replay)["version"] != float64(3) {
		t.Fatalf("restore replay changed version: %v", replay)
	}
	if len(arr(call(http.MethodGet, "/v1/tasks?deleted=true", nil, http.StatusOK), "tasks")) != 0 {
		t.Fatal("restored task stayed in the deleted list")
	}

	active := call(http.MethodPost, "/v1/tasks", map[string]any{"title": "活跃任务"}, http.StatusCreated)
	activeID := taskOf(active)["id"].(string)
	notDeleted := call(http.MethodPost, "/v1/tasks/"+activeID+"/purge", map[string]any{}, http.StatusConflict)
	if obj(notDeleted, "error")["code"] != "TASK_NOT_DELETED" {
		t.Fatalf("purge active = %v", notDeleted)
	}

	call(http.MethodDelete, "/v1/tasks/"+id+"?version=3", nil, http.StatusNoContent)
	call(http.MethodPost, "/v1/tasks/"+id+"/purge", map[string]any{"version": 3}, http.StatusConflict)
	purged := call(http.MethodPost, "/v1/tasks/"+id+"/purge", map[string]any{"version": 4}, http.StatusOK)
	if taskOf(purged)["purgedAt"] == nil || taskOf(purged)["version"] != float64(5) {
		t.Fatalf("purge = %v", purged)
	}
	purgedReplay := call(http.MethodPost, "/v1/tasks/"+id+"/purge", map[string]any{}, http.StatusOK)
	if taskOf(purgedReplay)["version"] != float64(5) {
		t.Fatalf("purge replay changed version: %v", purgedReplay)
	}
	if len(arr(call(http.MethodGet, "/v1/tasks?deleted=true", nil, http.StatusOK), "tasks")) != 0 {
		t.Fatal("purged task stayed in the deleted list")
	}
	restorePurged := call(http.MethodPost, "/v1/tasks/"+id+"/restore", map[string]any{}, http.StatusConflict)
	if obj(restorePurged, "error")["code"] != "TASK_PURGED" {
		t.Fatalf("restore purged = %v", restorePurged)
	}
}

func TestTaskRestoreAndPurgeRespectWorkspaceIsolation(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()
	status, created, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/tasks",
		map[string]any{"title": "工作区任务"}, nil)
	if status != http.StatusCreated {
		t.Fatalf("create = %d %s", status, raw)
	}
	id := created["task"].(map[string]any)["id"].(string)
	if status, _, raw := requestJSON(t, client, http.MethodDelete,
		server.URL+"/v1/tasks/"+id+"?version=1", nil, nil); status != http.StatusNoContent {
		t.Fatalf("delete = %d %s", status, raw)
	}

	register := map[string]string{"email": "trash-other@example.test", "password": "synthetic-beta-password"}
	status, session, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/auth/register", register, nil)
	if status != http.StatusCreated {
		t.Fatalf("register = %d %s", status, raw)
	}
	headers := map[string]string{"Authorization": "Bearer " + session["token"].(string)}
	for _, path := range []string{"/v1/tasks/" + id + "/restore", "/v1/tasks/" + id + "/purge"} {
		status, body, raw := requestJSON(t, client, http.MethodPost, server.URL+path, map[string]any{}, headers)
		if status != http.StatusNotFound || body["error"].(map[string]any)["code"] != "NOT_FOUND" {
			t.Fatalf("%s = %d %s", path, status, raw)
		}
	}
}

func TestCategoryDeleteRejectedWhenInUse(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	caller := planningCaller{t, server.Client(), server.URL, nil}
	create := map[string]any{"name": "在用分类", "color": "#123456", "icon": "", "deleted": false}
	caller.put("category", "used-category", "create-used-category", 0, create, 200)
	status, created, raw := requestJSON(t, caller.client, http.MethodPost, caller.base+"/v1/tasks",
		map[string]any{"title": "使用分类", "categoryId": "used-category"}, nil)
	if status != http.StatusCreated {
		t.Fatalf("create task = %d %s", status, raw)
	}
	taskID := created["task"].(map[string]any)["id"].(string)

	rejected := caller.put("category", "used-category", "delete-used-category", 1,
		map[string]any{"name": "在用分类", "color": "#123456", "icon": "", "deleted": true}, 409)
	if obj(rejected, "error")["code"] != "CATEGORY_IN_USE" {
		t.Fatalf("delete in-use category = %v", rejected)
	}

	if status, _, raw := requestJSON(t, caller.client, http.MethodDelete,
		caller.base+"/v1/tasks/"+taskID+"?version=1", nil, nil); status != http.StatusNoContent {
		t.Fatalf("delete task = %d %s", status, raw)
	}
	caller.put("category", "used-category", "delete-free-category", 1,
		map[string]any{"name": "在用分类", "color": "#123456", "icon": "", "deleted": true}, 200)
}

func TestSyncRestoreCannotRevivePurgedTask(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	c := planningCaller{t, server.Client(), server.URL, nil}
	created := c.call("POST", "/v1/tasks", map[string]any{"id": "sync-purged-task", "title": "彻底删除"}, 201)
	if obj(created, "task")["version"] != float64(1) {
		t.Fatalf("create = %v", created)
	}
	c.call("DELETE", "/v1/tasks/sync-purged-task?version=1", nil, 204)
	c.call("POST", "/v1/tasks/sync-purged-task/purge", map[string]any{"version": 2}, 200)

	rejected := c.push("restore", "sync-purged-task", "revive-after-purge", 3, nil, 409)
	if obj(rejected, "error")["code"] != "TASK_PURGED" {
		t.Fatalf("sync restore purged = %v", rejected)
	}
	detail := c.call("GET", "/v1/tasks/sync-purged-task?includeDeleted=true", nil, 200)
	if obj(detail, "task")["purgedAt"] == nil {
		t.Fatalf("purged task was revived: %v", detail)
	}
}

func TestSyncRestoreFallsBackToInboxWhenOriginalProjectArchived(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	c := planningCaller{t, server.Client(), server.URL, nil}
	c.call("POST", "/v1/projects", map[string]any{
		"id": "archived-home", "name": "旧清单", "mutationId": "create-archived-home",
		"baseVersion": 0, "updatedAt": 1790000000000,
	}, 201)
	c.call("POST", "/v1/tasks", map[string]any{
		"id": "archived-home-task", "title": "旧任务", "projectId": "archived-home",
	}, 201)
	c.call("DELETE", "/v1/tasks/archived-home-task?version=1", nil, 204)
	c.call("PATCH", "/v1/projects/archived-home", map[string]any{
		"name": "旧清单", "archived": true,
		"mutationId": "archive-home", "baseVersion": 1, "updatedAt": 1790000001000,
	}, 200)

	restored := c.push("restore", "archived-home-task", "restore-archived-home", 2,
		map[string]string{"projectId": "archived-home"}, 200)
	row := arr(restored, "entities")[0].(map[string]any)
	if row["projectId"] != "inbox" || row["deletedAt"] != nil {
		t.Fatalf("restore archived home = %v", row)
	}
}
