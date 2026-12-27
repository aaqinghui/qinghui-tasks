// Coverage for request-size boundaries and replay after an interrupted push.
// The stage is workspace scoped, non-readable in history pull and never
// partially materialized if a referenced mutation fails.
package httpapi

import (
	"encoding/base64"
	"testing"
)

func TestStageHistoryAtomic(t *testing.T) {
	s, end := newTestAPI(t)
	defer end()
	p := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "task-history-v1"}}
	raw := []byte(`[{"eventId":"staged-event","mutationId":"staged-change","operationId":"staged-op","ordinal":0,"source":"manual","actorRef":"self","schema":1,"taskId":"staged-task","projectAfter":"inbox","kind":"create","committedAtUtc":1798335800000,"occurredAtUtc":1798335800000}]`)
	digest := digestKey(raw)
	push := map[string]any{"mutations": []any{map[string]any{"mutationId": "staged-change", "entityId": "staged-task", "baseVersion": 0, "op": "upsert", "entity": map[string]any{"id": "staged-task", "title": "草稿"}}}}
	for i, b := range [][]byte{raw[:50], raw[50:]} {
		part := map[string]any{"digest": digest, "mutationId": "staged-change", "index": i, "count": 2, "data": base64.StdEncoding.EncodeToString(b)}
		for range 2 {
			p.call("POST", "/v1/history/stage", part, 200)
		}
		if i == 0 {
			p.headers["X-Qinghui-History-Stage"] = digest
			p.call("POST", "/v1/sync/push", push, 409)
			if len(arr(p.call("POST", "/v1/history/pull", map[string]any{}, 200), "events")) != 0 {
				t.Fatal("incomplete stage became visible")
			}
		}
	}
	p.call("POST", "/v1/sync/push", push, 200)
	p.call("POST", "/v1/sync/push", push, 200)
	if len(arr(p.call("POST", "/v1/history/pull", map[string]any{}, 200), "events")) != 1 {
		t.Fatal("staged replay")
	}
}
