// Real workspace-scoped navigation endpoint. Request IDs are immutable.
// Test old clients and stale writes separately from the task change stream.
// No external credentials or storage are required.
package httpapi

import (
	"encoding/json"
	"testing"
)

func TestNavigationPreferences(t *testing.T) {
	s, stop := newTestAPI(t)
	defer stop()
	a := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "navigation-preferences-v1"}}
	const pull = "/v1/navigation/pull"
	const push = "/v1/navigation/push"
	const id = "101deaa1-3a55-4221-8b4b-dda9b06ee7a1"
	if len(arr(a.call("POST", pull, map[string]any{}, 200), "heads")) != 0 {
		t.Fatal("expected empty navigation")
	}
	record := func(sequence int, mode string) map[string]any {
		clock := map[string]any{id: sequence}
		data, _ := json.Marshal(map[string]any{"format": "qinghui.navigation", "version": 1, "source": digestKey([]byte("fixture")), "writer": id, "sequence": sequence, "values": map[string]any{"shell.main_tabs": []string{"tasks", "assistant"}, "shell.main_tabs_mode": mode}, "clocks": map[string]any{"shell.main_tabs": clock, "shell.main_tabs_mode": clock}})
		return map[string]any{"body": string(data), "digest": digestKey(data)}
	}
	a.call("POST", push, record(1, "more"), 200)
	a.call("POST", push, record(1, "more"), 200)
	a.call("POST", push, record(1, "scroll"), 409)
	a.call("POST", push, record(2, "unknown"), 422)
	a.call("POST", push, record(2, "scroll"), 200)
	a.call("POST", push, record(1, "more"), 409)
	if len(arr(a.call("POST", pull, map[string]any{}, 200), "heads")) != 1 {
		t.Fatal("unexpected navigation count")
	}
	a = planningCaller{t, s.Client(), s.URL, map[string]string{}}
	a.call("POST", pull, map[string]any{}, 403)
}
