// The private matrix has its own version and operation receipts. Round-trip
// through the real router and temporary SQLite instead of mocking handlers.
// A stale write must leave both the principal and the workspace stream intact.
package httpapi

import (
	"encoding/json"
	"fmt"
	"github.com/qinghui/tasks-server/internal/store"
	"os"
	"reflect"
	"strings"
	"testing"
	"time"
)

func TestMatrixDocumentBoundary(t *testing.T) {
	var f struct {
		Width, Extra     int
		ID, Name, Digest string
	}
	raw, err := os.ReadFile("../../../test/fixtures/matrix_boundary.json")
	if err != nil || json.Unmarshal(raw, &f) != nil {
		t.Fatal("missing matrix fixture", err)
	}
	p := ruleObject{"name": f.Name, "id": f.ID, "mode": "axes", "exceptions": []any{}}
	doc := ruleObject{"schema": 1, "activeId": f.ID, "profiles": []any{p}}
	count := 0
	for _, k := range []string{"importance", "urgency"} {
		var conditions []any
		for j := 0; j < 16; j++ {
			ids := []string{}
			for i := 0; i < 64; i++ {
				n := f.Width
				if count < f.Extra {
					n++
				}
				count++
				ids = append(ids, fmt.Sprintf("%02d", i)+strings.Repeat("a", n))
			}
			conditions = append(conditions, ruleObject{"type": "category", "ids": ids})
		}
		p[k] = ruleObject{"match": "any", "include": conditions, "exclude": []any{}}
	}
	raw, _ = json.Marshal(doc)
	canonical, valid := normalizeMatrix(raw)
	if !valid || len(canonical) != 256*1024 || digestKey(canonical) != f.Digest {
		t.Fatalf("canonical size/digest mismatch %d", len(canonical))
	}
	p["name"] = f.Name + "x"
	raw, _ = json.Marshal(doc)
	if _, ok := normalizeMatrix(raw); ok {
		t.Fatal("oversize accepted")
	}
}

func TestPersonalMatrixRules(t *testing.T) {
	s, db, stop := newTestAPIWithDB(t)
	defer stop()
	a := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "matrix-rules-v1"}}
	const path = "/v1/me/matrix-rules"
	if a.call("GET", path, nil, 200)["version"] != float64(0) {
		t.Fatal("expected no rules")
	}
	doc := map[string]any{"schema": 1, "activeId": "builtin:deadline@1", "profiles": []any{}}
	cmd := map[string]any{"mutationId": "save-private-rules", "baseVersion": 0, "document": doc}
	first := a.call("PUT", path, cmd, 200)
	if first["version"] != float64(1) || !reflect.DeepEqual(a.call("GET", path, nil, 200), first) {
		t.Fatal(first)
	}
	if !reflect.DeepEqual(a.call("PUT", path, cmd, 200), first) {
		t.Fatal("receipt changed")
	}
	now := time.Now().UTC()
	for _, row := range []any{
		&store.User{ID: "another", Email: "another@example.com", PasswordHash: "fixture", Status: "active", InstanceRole: store.InstanceRoleUser, CreatedAt: now, UpdatedAt: now},
		&store.WorkspaceMember{WorkspaceID: "ws_default", UserID: "another", Role: "member", CreatedAt: now, UpdatedAt: now},
		&store.AuthSession{ID: "another-session", UserID: "another", WorkspaceID: "ws_default", TokenHash: hashSessionToken("another-token"), DeviceID: "test-device", DeviceName: "Test", ExpiresAt: now.Add(time.Hour), LastUsedAt: &now, CreatedAt: now},
	} {
		if err := db.Create(row).Error; err != nil {
			t.Fatal(err)
		}
	}
	b := planningCaller{t, s.Client(), s.URL, map[string]string{"Authorization": "Bearer another-token"}}
	if b.call("GET", path, nil, 200)["version"] != float64(0) {
		t.Fatal("another member read personal data")
	}
	b.call("PUT", path, map[string]any{"mutationId": "save-private-rules", "baseVersion": 0, "document": map[string]any{"schema": 1, "activeId": "builtin:priority@1", "profiles": []any{}}}, 200)
	if !reflect.DeepEqual(a.call("GET", path, nil, 200), first) {
		t.Fatal("member overwrote another user's rules")
	}
	doc["activeId"] = "builtin:classic@1"
	a.call("PUT", path, cmd, 409)
	cmd["mutationId"] = "stale-private-rules"
	a.call("PUT", path, cmd, 409)
	cmd["baseVersion"] = 1
	doc["profiles"] = []any{map[string]any{"id": "11111111-1111-4111-8111-111111111111", "name": "个人", "mode": "axes", "exceptions": []any{}, "importance": map[string]any{"match": "never", "include": []any{}, "exclude": []any{}}, "urgency": map[string]any{"match": "any", "include": []any{map[string]any{"type": "window", "days": 1, "overdue": true, "source": "deadlineFirst", "unknown": 1}}, "exclude": []any{}}}}
	a.call("PUT", path, cmd, 400)
	if !reflect.DeepEqual(a.call("GET", path, nil, 200), first) {
		t.Fatal("bad write changed rules")
	}
	doc["profiles"] = []any{}
	if a.call("PUT", path, cmd, 200)["version"] != float64(2) {
		t.Fatal("missing second version")
	}
}
