// Workspace API vectors for atomic history, idempotent delivery and redaction.
// All data is synthetic and scoped to the temporary test workspace.
// No external credentials or object storage are required.
package httpapi

import (
	"strings"
	"testing"
)

func TestSeriesBaselineNegotiation(t *testing.T) {
	s, stop := newTestAPI(t)
	defer stop()
	p := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "task-history-v1,task-history-series-v1"}}
	p.call("POST", "/v1/tasks", map[string]any{"title": "旧重复任务", "id": "legacy-series"}, 201)
	proof := map[string]any{"kind": "seriesBaseline", "schema": 1, "taskId": "legacy-series", "eventId": "proof-id", "operationId": "proof-id", "mutationId": "proof-id",
		"source": "unknown", "actorRef": "unknown", "ordinal": 0, "committedAtUtc": 1771234000752, "occurredAtUtc": 1771234000752,
		"seriesGeneration": "baseline-" + strings.Repeat("a", 64), "to": "baseline-" + strings.Repeat("b", 64), "from": []string{"until", "interval"}}
	p.call("POST", "/v1/history/push", map[string]any{"events": []any{proof}}, 200)
	proof["from"] = []string{"note"}
	p.call("POST", "/v1/history/push", map[string]any{"events": []any{proof}}, 400)
	active := p.call("POST", "/v1/history/pull", map[string]any{}, 200)
	if active["seriesBaselines"] != true || len(arr(active, "events")) != 2 {
		t.Fatal("new client did not receive proof", active)
	}
	p.headers = map[string]string{"X-Qinghui-Capabilities": "task-history-v1"}
	old := p.call("POST", "/v1/history/pull", map[string]any{}, 200)
	if len(arr(old, "events")) != 1 || old["cursor"] != active["cursor"] {
		t.Fatal("legacy reader cannot consume proof", old)
	}
}

func TestTaskHistoryTransport(t *testing.T) {
	s, stop := newTestAPI(t)
	defer stop()
	p := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "task-history-v1,task-history-text-v1"}}
	const task = "history-task"
	const mutation = "history-create-1"
	fact := map[string]any{"eventId": "evt-001", "mutationId": mutation, "operationId": "op-001", "ordinal": 0, "source": "assistant", "actorRef": "self", "schema": 1, "taskId": task, "projectAfter": "inbox", "kind": "create", "committedAtUtc": 1798335800000, "occurredAtUtc": 1798335800000, "text": true}
	change := map[string]any{"mutationId": mutation, "entityId": task, "baseVersion": 0, "op": "upsert", "entity": map[string]any{"id": task, "title": "原始任务"}, "history": []any{fact}}
	batch := map[string]any{"mutations": []any{change}}
	p.call("POST", "/v1/sync/push", batch, 200)
	p.call("POST", "/v1/sync/push", batch, 200)
	pull := func(text bool) map[string]any {
		return p.call("POST", "/v1/history/pull", map[string]any{"includeText": text}, 200)
	}
	if len(arr(pull(false), "events")) != 1 {
		t.Fatal("missing or duplicate event")
	}
	if obj(pull(false), "confirmedVersions")["evt-001"] != float64(1) {
		t.Fatal("missing transaction-bound version")
	}
	data := map[string]any{"id": "evt-001", "after": "原始任务", "expires": nil}
	p.call("POST", "/v1/history/push", map[string]any{"texts": []any{data}}, 200)
	if len(arr(pull(false), "texts")) != 0 || len(arr(pull(true), "texts")) != 1 {
		t.Fatal("content scope")
	}
	p.call("POST", "/v1/history/push", map[string]any{"redactions": []any{map[string]any{"kind": "text", "target": "evt-001"}}}, 200)
	p.call("POST", "/v1/history/push", map[string]any{"texts": []any{data}}, 200)
	if len(arr(pull(true), "texts")) != 0 || len(arr(pull(true), "redactions")) != 1 {
		t.Fatal("redacted text revived")
	}
	fact["source"] = "manual"
	p.call("POST", "/v1/history/push", map[string]any{"events": []any{fact}}, 409)
	fact["eventId"] = "evt-002"
	fact["taskId"] = "does-not-exist"
	p.call("POST", "/v1/history/push", map[string]any{"events": []any{fact}}, 400)
}
func TestTaskHistoryDirectWrite(t *testing.T) {
	s, stop := newTestAPI(t)
	defer stop()
	p := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "task-history-v1"}}
	p.call("POST", "/v1/tasks", map[string]any{"title": "直写任务", "id": "direct-task"}, 201)
	result := p.call("POST", "/v1/history/pull", map[string]any{}, 200)
	if len(arr(result, "events")) != 1 || arr(result, "events")[0].(map[string]any)["kind"] != "create" {
		t.Fatal(result)
	}
	p.call("POST", "/v1/history/pull", map[string]any{"includeText": true}, 400)
}
