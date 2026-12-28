// Direct entry points have no Flutter event envelope. Keep receipt retries
// idempotent and distinguish instance updates from recurrence rule edits.
// These requests use the same temporary authenticated server as sync tests.
package httpapi

import "testing"

func TestDirectInstanceAndProjectActivity(t *testing.T) {
	s, end := newTestAPI(t)
	defer end()
	p := planningCaller{t, s.Client(), s.URL, nil}
	p.call("POST", "/v1/tasks", map[string]any{"id": "trip", "title": "出行", "dueDate": "2026-01-05", "repeat": map[string]any{"type": "daily"}}, 201)
	p.call("PATCH", "/v1/tasks/trip", map[string]any{"version": 1, "repeat": map[string]any{"type": "daily", "instances": map[string]any{"2026-01-05": map[string]any{"completed": true}}}}, 200)
	project := projectCommand("activity-create", "初稿", 0)
	project["id"] = "travel"
	p.call("POST", "/v1/projects", project, 201)
	for range 2 {
		p.call("PATCH", "/v1/projects/travel", projectCommand("activity-edit", "终稿", 1), 200)
	}
	p.headers = map[string]string{"X-Qinghui-Capabilities": "task-history-v1"}
	got := arr(p.call("POST", "/v1/history/pull", map[string]any{}, 200), "events")
	seen := map[string]int{}
	for _, row := range got {
		e := row.(map[string]any)
		k := e["kind"].(string)
		seen[k]++
		if e["coverage"] != "server" {
			t.Fatal("missing receipt-time label", e)
		}
		if k == "complete" && e["originalDate"] != "2026-01-05" {
			t.Fatal("missing date", e)
		}
	}
	if seen["complete"] != 1 || seen["repeat"] != 0 || seen["projectName"] != 1 || seen["projectCreate"] != 1 {
		t.Fatal(seen)
	}
}
