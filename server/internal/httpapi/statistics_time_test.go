// A backup without a completion clock must not grow a completion on upload.
// Exercise raw JSON presence through real sync mutations including legacy edits.
// A later genuine completion is still timestamped by the normal command.
package httpapi

import "testing"

func TestStatisticsUnknownCompletion(t *testing.T) {
	s, stop := newTestAPI(t)
	defer stop()
	capable := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "project-folder-sync, task-time-unknown-v1"}}
	old := planningCaller{t, s.Client(), s.URL, nil}
	push := func(client planningCaller, id string, version int, state string, stamp any) map[string]any {
		entity := map[string]any{"title": id, "status": state, "completedAt": stamp, "createdAt": "1970-01-01T00:00:00Z"}
		mutation := map[string]any{"mutationId": id, "entityId": "stat-old", "entityType": "task", "op": "upsert", "baseVersion": version, "entity": entity}
		res := client.call("POST", "/v1/sync/push", map[string]any{"deviceId": "stat-a", "mutations": []any{mutation}}, 200)
		return res["entities"].([]any)[0].(map[string]any)
	}
	if r := push(capable, "import-old", 0, "completed", nil); r["completedAt"] != nil {
		t.Errorf("invented completion: %v", r["completedAt"])
	}
	if r := push(old, "rename-old", 1, "completed", nil); r["completedAt"] != nil {
		t.Errorf("legacy rename invented completion: %v", r["completedAt"])
	}
	push(capable, "reopen-old", 2, "open", nil)
	const when = "2026-12-23T10:00:00Z"
	if r := push(capable, "complete-again", 3, "completed", when); r["completedAt"] != when {
		t.Fatalf("missing real completion: %v", r)
	}
}

func TestNegotiatedSyncRequiresExplicitTimes(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	caller := planningCaller{t, server.Client(), server.URL, map[string]string{"X-Qinghui-Capabilities": taskTimeCapability}}
	for _, key := range []string{"createdAt", "completedAt"} {
		for _, bad := range []string{"missing", "not-a-clock"} {
			t.Run(key+"-"+bad, func(t *testing.T) {
				c := caller
				c.t = t
				entity := map[string]any{"title": "旧任务", "status": "completed", "createdAt": "1970-01-01T00:00:00Z", "completedAt": nil}
				if bad == "missing" {
					delete(entity, key)
				} else {
					entity[key] = bad
				}
				mutation := map[string]any{"mutationId": "clock-test-" + t.Name(), "entityId": "clock-" + key + bad, "entityType": "task", "op": "upsert", "entity": entity}
				c.call("POST", "/v1/sync/push", map[string]any{"deviceId": "clock-test", "mutations": []any{mutation}}, 400)
			})
		}
	}
}
