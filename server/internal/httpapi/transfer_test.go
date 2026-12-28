// Check the real mutation and pull routes. Clearing extra alarms alone does
// not suppress the local schedule alarm, so a silent task needs a durable flag.
// Legacy devices cannot receive a workspace containing muted schedules.
package httpapi

import "testing"

func TestSilentTransfer(t *testing.T) {
	s, stop := newTestAPI(t)
	defer stop()
	modern := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "task-schedule-reminder-v1"}}
	legacy := planningCaller{t, s.Client(), s.URL, nil}
	push := func(id string, v int, flag any) map[string]any {
		item := map[string]any{"title": id, "dueDate": "2027-01-01", "dueTime": "09:00", "reminderTimes": []string{"08:50"}, "reminderAnchors": []string{"end"}}
		if flag != nil {
			item["scheduleReminderEnabled"] = flag
		}
		mutation := map[string]any{"mutationId": "transfer-" + id, "entityId": "muted", "entityType": "task", "op": "upsert", "baseVersion": v, "entity": item}
		res := modern.call("POST", "/v1/sync/push", map[string]any{"deviceId": "transfer", "mutations": []any{mutation}}, 200)
		return res["entities"].([]any)[0].(map[string]any)
	}
	if row := push("meeting", 0, false); row["scheduleReminderEnabled"] != false {
		t.Fatalf("mute lost: %v", row)
	}
	if row := push("edited", 1, nil); row["scheduleReminderEnabled"] != false {
		t.Fatal("rename enabled alarm")
	}
	legacy.call("POST", "/v1/sync/pull", map[string]any{"deviceId": "old"}, 426)
	if row := push("enable", 2, true); row["scheduleReminderEnabled"] != true {
		t.Fatal("explicit enable failed")
	}
}

func TestGuardedUndoRetainsNewChildren(t *testing.T) {
	s, stop := newTestAPI(t)
	defer stop()
	c := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "guarded-import-undo-v1"}}
	send := func(mid, id, op string, base int, entity map[string]any, status int) {
		mutation := map[string]any{"mutationId": mid, "entityId": id, "entityType": "task", "op": op, "baseVersion": base, "entity": entity}
		c.call("POST", "/v1/sync/push", map[string]any{"deviceId": "test-device", "mutations": []any{mutation}}, status)
	}
	send("create-parent", "p", "upsert", 0, map[string]any{"title": "Parent"}, 200)
	send("create-child", "c", "upsert", 0, map[string]any{"title": "Child", "parentId": "p"}, 200)
	send("undo-parent", "p", "delete", 1, map[string]any{"importUndo": "undo-test-group"}, 409)
	send("create-second", "p2", "upsert", 0, map[string]any{"title": "Other"}, 200)
	send("undo-second", "p2", "delete", 1, map[string]any{"importUndo": "undo-test-two"}, 200)
	send("child-offline", "b", "upsert", 0, map[string]any{"title": "Child", "parentId": "p2"}, 409)
}

func TestAlarmCapabilityAppliesToCRUD(t *testing.T) {
	for _, kind := range []string{"create", "patch", "occurrence"} {
		t.Run(kind, func(t *testing.T) {
			server, stop := newTestAPI(t)
			defer stop()
			client := planningCaller{t, server.Client(), server.URL, map[string]string{"X-Qinghui-Capabilities": scheduleCapability}}
			old := planningCaller{t, server.Client(), server.URL, nil}
			row := map[string]any{"title": "Alarm", "id": "crud-task", "dueDate": "2027-01-02", "dueTime": "09:00"}
			if kind == "create" {
				row["scheduleReminderEnabled"] = false
			}
			if kind == "occurrence" {
				row["repeat"] = map[string]any{"type": "daily", "interval": 1, "instances": map[string]any{"2027-01-02": map[string]any{"scheduleReminderEnabled": false}}}
			}
			client.call("POST", "/v1/tasks", row, 201)
			if kind == "patch" {
				client.call("PATCH", "/v1/tasks/crud-task", map[string]any{"scheduleReminderEnabled": false, "version": 1}, 200)
			}
			old.call("POST", "/v1/sync/pull", map[string]any{"deviceId": "old"}, 426)
			client.call("POST", "/v1/sync/pull", map[string]any{"deviceId": "new"}, 200)
		})
	}
}
