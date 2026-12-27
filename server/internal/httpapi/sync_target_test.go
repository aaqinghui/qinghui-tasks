// Verify identity and permanent deletion through authenticated HTTP requests.
// A stale destination must be rejected before mutations or receipts are read.
// Legacy hide/undo remains covered by TestSyncTrashPurgeAndUndoKeepTheTombstone.
package httpapi

import (
	"net/http"
	"testing"
)

func TestExpectedSyncDestination(t *testing.T) {
	a, done := newTestAPI(t)
	defer done()
	b, finish := newTestAPI(t)
	defer finish()
	_, first, _ := requestJSON(t, a.Client(), "GET", a.URL+"/v1/me", nil, nil)
	_, second, _ := requestJSON(t, b.Client(), "GET", b.URL+"/v1/me", nil, nil)
	id, ok := first["instanceId"].(string)
	if !ok || id == "" || id == second["instanceId"] {
		t.Fatalf("instances not distinct: %v, %v", id, second["instanceId"])
	}
	status, auth, _ := requestJSON(t, a.Client(), "POST", a.URL+"/v1/auth/login", map[string]any{"email": "test@example.com", "password": "secret123"}, map[string]string{"Authorization": ""})
	if status != 200 || auth["instanceId"] != id {
		t.Fatal("login and me did not agree")
	}
	h := map[string]string{"X-Qinghui-Instance": id, "X-Qinghui-User": "user_test", "X-Qinghui-Workspace": "ws_default"}
	for k, v := range h {
		h[k] = "different"
		status, _, raw := requestJSON(t, a.Client(), "POST", a.URL+"/v1/tasks", map[string]any{"title": "must not be published"}, h)
		if status != http.StatusConflict {
			t.Fatalf("scope %s status %d: %s", k, status, raw)
		}
		h[k] = v
	}
	status, after, _ := requestJSON(t, a.Client(), "GET", a.URL+"/v1/me", nil, h)
	if status != 200 || after["revision"] != first["revision"] {
		t.Fatal("wrong destination changed revision")
	}
}

func TestFinalPurgeBlocksOldWriters(t *testing.T) {
	s, done := newTestAPI(t)
	defer done()
	post := func(path string, body any) (int, map[string]any) {
		code, result, _ := requestJSON(t, s.Client(), "POST", s.URL+"/v1/"+path, body, nil)
		return code, result
	}
	_, data := post("tasks", map[string]any{"title": "永久清除"})
	id := data["task"].(map[string]any)["id"].(string)
	mutate := func(mid string, version int, entity any) (int, map[string]any) {
		m := map[string]any{"entityId": id, "entityType": "task", "op": "delete", "baseVersion": version, "mutationId": mid}
		if entity != nil {
			m["entity"] = entity
		}
		return post("sync/push", map[string]any{"mutations": []any{m}, "deviceId": "test-device"})
	}
	if c, _ := mutate("delete-fixture", 1, nil); c != 200 {
		t.Fatal(c)
	}
	terminal := map[string]any{"purgeFinal": true, "purgedAt": "2026-11-30T09:00:00Z"}
	code, p := mutate("purge-fixture", 2, terminal)
	if code != 200 || p["entities"].([]any)[0].(map[string]any)["purgeFinal"] != true {
		t.Fatalf("no final marker %d %v", code, p)
	}
	if c, again := mutate("purge-fixture", 2, terminal); c != 200 || again["revision"] != p["revision"] {
		t.Fatal(c, again)
	}
	for _, entity := range []any{nil, map[string]any{}, map[string]any{"purgedAt": nil}, map[string]any{"purgeFinal": false, "purgedAt": nil}} {
		for _, version := range []int{0, 2, 3} {
			c, b := mutate("legacy-attempt", version, entity)
			if c != 409 {
				t.Fatalf("old deletion changed final state: %d %v", c, b)
			}
		}
	}
	if c, _ := mutate("purge-fixture", 2, map[string]any{"purgedAt": nil}); c != 409 {
		t.Fatal("receipt reused with another intent")
	}
	if c, _ := post("tasks/"+id+"/restore", map[string]any{"version": 3}); c != 409 {
		t.Fatal("restored", c)
	}
	_, last := post("sync/pull", map[string]any{"sinceRevision": 0})
	if last["revision"] != p["revision"] || len(last["changes"].([]any)) != 3 {
		t.Fatal(last)
	}
}
