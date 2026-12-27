// Use the public task endpoint for new writes. Inject a historical malformed
// event into the isolated SQLite log to reproduce the legacy pagination case.
// Pulling it must not modify the original log or obscure the subsequent fix.
package httpapi

import (
	"encoding/json"
	"fmt"
	"testing"

	"github.com/qinghui/tasks-server/internal/store"
)

func TestRepeatValidationBeforeLogging(t *testing.T) {
	s, closeServer := newTestAPI(t)
	defer closeServer()
	for i, rule := range []string{
		`{"type":"daily","instances":{"2026-12-22":{"reminderTimes":["09:00","25:30"]}}}`,
		`{"type":"daily","instances":{"2026-12-22":{"reminderTimes":["12:60"]}}}`,
		`{"type":"daily","instances":{"2026-12-22":{"reminderTimes":[""]}}}`,
		`{"type":"daily","endType":"count","endCount":0}`,
		`{"type":"yearly_lunar","lunarMonth":13,"lunarDay":2}`,
		`{"type":"yearly_lunar","lunarMonth":1,"lunarDay":31}`,
		`{"type":"monthly","monthlyRepeatMode":"weekday","monthlyWeekRules":[{"order":0,"weekday":1}]}`,
		`{"type":"monthly","monthlyRepeatMode":"weekday","monthlyWeekOrder":1,"monthlyWeekday":7}`,
		`{"type":"daily","instances":{"2026-12-22":{"checklistItems":[{"completed":1}]}}}`,
		`{"type":"daily","instances":{"2026-12-22":{"tagIds":[42]}}}`,
		`{"type":"daily","instances":{"2026-12-22":{"endTime":"25:30"}}}`,
		`{"type":"daily","endType":"date","endDate":"2026-02-31"}`,
		`{"enabled":true}`,
	} {
		result, _, _ := requestJSON(t, s.Client(), "POST", s.URL+"/v1/tasks", map[string]any{"id": fmt.Sprintf("bad-rule-%d", i), "title": "非法规则", "repeat": json.RawMessage(rule)}, nil)
		if result != 400 {
			t.Errorf("rule %d got %d, want 400", i, result)
		}
	}
	c := planningCaller{t, s.Client(), s.URL, nil}
	p := c.call("POST", "/v1/sync/pull", map[string]any{"sinceRevision": 0, "limit": 200}, 200)
	if len(p["changes"].([]any)) != 0 {
		t.Error("invalid rules reached the log")
	}
}

func TestRepeatReminderClearsAndBoundaries(t *testing.T) {
	s, closeServer := newTestAPI(t)
	defer closeServer()
	c := planningCaller{t, s.Client(), s.URL, nil}
	for i, times := range [][]string{{}, {"0:00", "09:30", "23:59"}} {
		rule := map[string]any{"type": "daily", "instances": map[string]any{"2026-12-22": map[string]any{"reminderTimes": times}}}
		created := c.call("POST", "/v1/tasks", map[string]any{"id": fmt.Sprintf("times-%d", i), "title": "提醒", "repeat": rule, "dueDate": "2026-12-21", "reminderTimes": []string{"08:00"}}, 201)
		got := obj(obj(obj(obj(created, "task"), "repeat"), "instances"), "2026-12-22")["reminderTimes"].([]any)
		if len(got) != len(times) {
			t.Fatal(got)
		}
		for j, v := range times {
			if got[j] != v {
				t.Fatal(got)
			}
		}
	}
}

func TestRepeatHistoricalPageAndCorrection(t *testing.T) {
	s, db, closeServer := newTestAPIWithDB(t)
	defer closeServer()
	c := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "task-repeat-quarantine-v1"}}
	id := "legacy-repeat"
	c.call("POST", "/v1/tasks", map[string]any{"id": id, "title": "需修正", "dueDate": "2026-12-21", "repeat": map[string]any{"type": "daily"}}, 201)
	var first store.SyncChange
	if err := db.Where("entity_id = ?", id).First(&first).Error; err != nil {
		t.Fatal(err)
	}
	var payload map[string]any
	if err := json.Unmarshal(first.PayloadJSON, &payload); err != nil {
		t.Fatal(err)
	}
	payload["repeat"] = map[string]any{"type": "daily", "endType": "count", "endCount": 0}
	bad, err := json.Marshal(payload)
	if err != nil {
		t.Fatal(err)
	}
	if err := db.Model(&first).Update("payload_json", string(bad)).Error; err != nil {
		t.Fatal(err)
	}
	c.call("PATCH", "/v1/tasks/"+id, map[string]any{"version": 1, "repeat": map[string]any{"type": "daily", "endType": "count", "endCount": 2}}, 200)
	var cursor any = 0
	for i := 0; i < 2; i++ {
		page := c.call("POST", "/v1/sync/pull", map[string]any{"sinceRevision": cursor, "limit": 1}, 200)
		changes := page["changes"].([]any)
		if len(changes) != 1 {
			t.Fatalf("page %d: %v", i, page)
		}
		row := changes[0].(map[string]any)
		rule := obj(obj(row, "entity"), "repeat")
		if i == 0 {
			if rule["type"] != "unsupported_legacy_rule" || obj(rule, "originalRule")["endCount"] != float64(0) {
				t.Fatalf("bad history not quarantined: %v", rule)
			}
		} else if rule["endCount"] != float64(2) {
			t.Fatalf("correction missing: %v", rule)
		}
		cursor = page["revision"]
	}
	var saved store.SyncChange
	if err := db.Where("entity_id = ? AND revision = ?", id, first.Revision).First(&saved).Error; err != nil || string(saved.PayloadJSON) != string(bad) {
		t.Fatal("historical payload was changed")
	}
}
