// Real authenticated handlers with isolated SQLite data and service clocks.
// Keep the habit cursor separate from the task revision and verify retries.
// The fixture uses explicit local dates even on hosts in other time zones.
package httpapi

import (
	"reflect"
	"testing"
)

func TestHabitAndStatisticsCapabilities(t *testing.T) {
	s, stop := newTestAPI(t)
	defer stop()
	p := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": taskTimeCapability}}
	caps := arr(p.call("GET", "/v1/metadata", nil, 200), "capabilities")
	if !reflect.DeepEqual(caps, []any{folderCapability, "habits-v1", "habit-journal-v1", "habit-preferences-v1", taskTimeCapability}) {
		t.Fatalf("missing capability: %v", caps)
	}
}

func TestHabitHistoryAndStatisticsTogether(t *testing.T) {
	s, stop := newTestAPI(t)
	defer stop()
	p := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": taskTimeCapability + ", " + historyCapability + ", " + historyTextCapability}}
	caps := arr(p.call("GET", "/v1/metadata", nil, 200), "capabilities")
	if !reflect.DeepEqual(caps, []any{folderCapability, "habits-v1", "habit-journal-v1", "habit-preferences-v1", taskTimeCapability, historyCapability, historyTextCapability}) {
		t.Fatalf("missing merged capability: %v", caps)
	}
}

func TestHabitProtocol(t *testing.T) {
	s, stop := newTestAPI(t)
	defer stop()
	a := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "habits-v1,habit-journal-v1"}}
	const pull = "/v1/habits/core/pull"
	const push = "/v1/habits/core/push"
	start := a.call("POST", pull, map[string]any{"cursor": 0}, 200)
	if len(arr(start, "groups")) != 0 {
		t.Fatal("expected empty history")
	}
	const id = "habit-001"
	const group = "create-group"
	const date = "2026-12-27"
	head := map[string]any{"name": "阅读", "kind": "minutes", "unit": "分钟", "step": 10, "period": "any", "startDay": date, "endDay": nil, "reminderMinutes": []int{720}, "journalShortcut": false, "iconKey": 2, "colorKey": 1, "sortKey": 1024, "archivedOn": nil, "deletedOn": nil, "createdAt": 1, "updatedAt": 1}
	rule := map[string]any{"target": 30, "mode": "daily", "weekdayMask": 0, "quotaDays": 0, "voidedAt": nil}
	change := func(g, kind, key, day string, v map[string]any) map[string]any {
		return map[string]any{"before": nil, "after": map[string]any{"type": kind, "id": key, "owner": id, "day": day, "value": v, "stamp": g}}
	}
	create := map[string]any{"groupId": group, "changes": []any{change(group, "habit", id, "", head), change(group, "rule", id+"@"+date, date, rule)}}
	result := a.call("POST", push, create, 200)
	if !reflect.DeepEqual(result, a.call("POST", push, create, 200)) {
		t.Fatal("retry changed receipt")
	}
	head["name"] = "另一份"
	a.call("POST", push, create, 409)
	bad := map[string]any{"groupId": "bad-day-1", "changes": []any{change("bad-day-1", "entry", "entry-00001", "2026-02-30", map[string]any{"amount": 1})}}
	a.call("POST", push, bad, 422)
	bad["groupId"] = "note-data-1"
	bad["changes"] = []any{change("note-data-1", "note", id+"@"+date, date, map[string]any{"text": "fixture", "updatedAt": 1, "cleared": false})}
	a.call("POST", push, bad, 422)
	a.call("POST", "/v1/habits/journal/push", bad, 200)
	page := a.call("POST", pull, map[string]any{"cursor": 0, "limit": 1}, 200)
	if len(arr(page, "groups")) != 1 || page["nextCursor"] != float64(1) || page["hasMore"] != false {
		t.Fatalf("unexpected page %v", page)
	}
	a.call("POST", "/v1/habits/preferences/pull", map[string]any{"cursor": 0}, 403)
	for _, skipped := range []bool{true, false} {
		day := "2026-12-29"
		if !skipped {
			day = "2026-12-30"
		}
		entryID := "amount-" + day
		entry := map[string]any{"groupId": entryID, "changes": []any{change(entryID, "entry", entryID, day, map[string]any{"amount": 1, "recordedAt": 1, "zone": "UTC", "offsetMinutes": 0, "backfilled": false, "voidedAt": nil})}}
		skipID := "skip-" + day
		skip := map[string]any{"groupId": skipID, "changes": []any{change(skipID, "day", id+"@"+day, day, map[string]any{"checks": map[string]any{}, "removedCheckIds": []string{}, "skipState": "skipped"})}}
		if skipped {
			a.call("POST", push, skip, 200)
			a.call("POST", push, entry, 409)
		} else {
			a.call("POST", push, entry, 200)
			a.call("POST", push, skip, 409)
		}
	}
	onlyThu := map[string]any{"target": 30, "mode": "weekdays", "weekdayMask": 8, "quotaDays": 0, "voidedAt": nil}
	a.call("POST", push, map[string]any{"groupId": "new-weekdays", "changes": []any{change("new-weekdays", "rule", id+"@2026-12-28", "2026-12-28", onlyThu)}}, 409)
	a.call("POST", push, map[string]any{"groupId": "next-weekdays", "changes": []any{change("next-weekdays", "rule", id+"@2027-01-01", "2027-01-01", onlyThu)}}, 200)
	a.call("POST", push, map[string]any{"groupId": "wrong-weekday", "changes": []any{change("wrong-weekday", "entry", "wrong-weekday", "2027-01-02", map[string]any{"amount": 1, "recordedAt": 1, "zone": "UTC", "offsetMinutes": 0, "backfilled": false, "voidedAt": nil})}}, 409)
}
