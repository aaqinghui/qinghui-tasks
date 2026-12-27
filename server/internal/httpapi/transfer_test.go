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
