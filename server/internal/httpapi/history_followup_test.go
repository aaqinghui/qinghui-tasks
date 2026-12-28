// Regression tests for late policy delivery and server edits between client
// commands. Use real handlers and synthetic personal workspaces.
// Unlinked historical text must honor the accepted policy on first download.
package httpapi

import (
	"testing"
	"time"
)

func TestHistoryRetentionAtEveryPage(t *testing.T) {
	s, closeServer := newTestAPI(t)
	defer closeServer()
	p := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "task-history-v1,task-history-text-v1"}}
	start := time.Now().UTC().AddDate(0, 0, -8)
	rows := []any{}
	for i := 0; i < 70; i++ {
		id := newID("policy")
		at := start.Add(time.Duration(i) * time.Minute).UnixMilli()
		days := 7
		if i == 69 {
			days = 90
		}
		rows = append(rows, map[string]any{"schema": 1, "actorRef": "self", "source": "manual", "kind": "retention", "ordinal": 0, "mutationId": id, "eventId": id, "operationId": id, "projectAfter": "inbox", "to": days, "occurredAtUtc": at, "committedAtUtc": at})
	}
	p.call("POST", "/v1/history/push", map[string]any{"events": rows}, 200)
	first := p.call("POST", "/v1/history/pull", map[string]any{"includeText": true}, 200)
	if first["hasMore"] != true {
		t.Fatal("missing second page")
	}
	for _, page := range []map[string]any{first, p.call("POST", "/v1/history/pull", map[string]any{"since": first["cursor"], "includeText": true}, 200)} {
		policy, ok := page["effectiveRetention"].(map[string]any)
		if !ok || policy["to"] != float64(90) || policy["eventId"] != rows[69].(map[string]any)["eventId"] {
			t.Fatal("missing effective policy", policy)
		}
	}
}

func TestHistoryOmittedCheckboxEqualsFalse(t *testing.T) {
	changes := []string{}
	emit := func(kind, item string, before, after any) error { changes = append(changes, kind); return nil }
	old := []any{map[string]any{"id": "row", "title": "旧", "completed": false}}
	next := []any{map[string]any{"id": "row", "title": "新"}}
	if err := compareHistoryItems(old, next, emit); err != nil {
		t.Fatal(err)
	}
	if err := compareHistoryItems(next, old, emit); err != nil {
		t.Fatal(err)
	}
	if len(changes) != 2 || changes[0] != "itemTitle" || changes[1] != "itemTitle" {
		t.Fatal(changes)
	}
}

func TestHistoryPolicyUpdatesPriorContent(t *testing.T) {
	for _, days := range []int{7, 90} {
		s, closeServer := newTestAPI(t)
		p := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "task-history-v1,task-history-text-v1"}}
		start := time.Now().UTC().AddDate(0, 0, -8)
		p.call("POST", "/v1/tasks", map[string]any{"id": "demo", "title": "行程"}, 201)
		fact := map[string]any{"schema": 1, "actorRef": "self", "source": "manual", "kind": "note", "ordinal": 0, "mutationId": "edit-rev1", "eventId": "edit-event", "operationId": "edit-op", "taskId": "demo", "text": true, "occurredAtUtc": start.UnixMilli(), "committedAtUtc": start.UnixMilli()}
		text := map[string]any{"id": "edit-event", "before": "旧文", "after": "新文", "expires": nil}
		if days == 90 {
			text["expires"] = start.AddDate(0, 0, 30).UnixMilli()
		}
		p.call("POST", "/v1/history/push", map[string]any{"events": []any{fact}, "texts": []any{text}}, 200)
		at := start.AddDate(0, 0, 1).UnixMilli()
		policy := map[string]any{"schema": 1, "actorRef": "self", "source": "manual", "kind": "retention", "ordinal": 0, "mutationId": "policy-1", "eventId": "policy-event", "operationId": "policy-op", "projectAfter": "inbox", "to": days, "occurredAtUtc": at, "committedAtUtc": at}
		p.call("POST", "/v1/history/push", map[string]any{"events": []any{policy}}, 200)
		p.call("POST", "/v1/history/push", map[string]any{"texts": []any{text}}, 200)
		page := p.call("POST", "/v1/history/pull", map[string]any{"includeText": true}, 200)
		got := arr(page, "texts")
		if days == 7 && len(got) != 0 {
			t.Error("an expired permanent note remains readable")
		}
		if days == 90 && (len(got) != 1 || got[0].(map[string]any)["expires"] != float64(start.AddDate(0, 0, 90).UnixMilli())) {
			t.Error("extension missing")
		}
		closeServer()
	}
}

func TestHistoryDirectInstanceChecklistAndParents(t *testing.T) {
	s, end := newTestAPI(t)
	defer end()
	p := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "task-history-v1"}}
	const d = "2026-01-05"
	step := func(done bool) []any {
		return []any{map[string]any{"id": "row1", "title": "一", "completed": done, "sortOrder": 0}}
	}
	config := func(done, checked bool) map[string]any {
		return map[string]any{"type": "daily", "instances": map[string]any{d: map[string]any{"completed": done, "checklistItems": step(checked)}}}
	}
	p.call("POST", "/v1/tasks", map[string]any{"id": "direct-edit", "title": "行程", "dueDate": d, "note": "甲", "repeat": map[string]any{"type": "daily"}, "status": "completed", "checklistItems": step(false)}, 201)
	p.call("PATCH", "/v1/tasks/direct-edit", map[string]any{"version": 1, "note": "乙", "repeat": config(false, true)}, 200)
	got := arr(p.call("POST", "/v1/history/pull", map[string]any{}, 200), "events")
	var note, stepDone, reopen bool
	for _, v := range got {
		e := v.(map[string]any)
		switch e["kind"] {
		case "note":
			parents, _ := e["parents"].([]any)
			note = len(parents) > 0
		case "itemComplete":
			stepDone = e["originalDate"] == d && e["itemId"] == "row1"
		case "reopen":
			reopen = e["originalDate"] == d
		}
	}
	if !note || !stepDone || !reopen {
		t.Fatalf("linked note=%v, itemComplete=%v, reopen=%v", note, stepDone, reopen)
	}
}
