// Exercise the authenticated profile protocol independently of task sync.
// A stale base cannot overwrite another edit, including a reset.
// A response lost after commit is recovered with the same operation ID.
package httpapi

import (
	"strings"
	"testing"
)

func TestProfileSync(t *testing.T) {
	s, closeAPI := newTestAPI(t)
	defer closeAPI()
	p := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "profile-nickname-v1"}}
	const read = "/v1/preferences/profile/pull"
	const send = "/v1/preferences/profile/push"
	in := map[string]any{"schema": 1, "id": "3637b723-d88a-4d71-9dc4-e63936ee6766", "base": 0, "value": "小满"}
	p.call("POST", read, map[string]any{}, 200)
	for i := 0; i < 2; i++ {
		if p.call("POST", send, in, 200)["version"] != float64(1) {
			t.Fatal("receipt")
		}
	}
	in["value"] = "替换"
	p.call("POST", send, in, 409)
	in["id"] = "9858cc03-e587-4486-8f4f-d76937085101"
	p.call("POST", send, in, 409)
	if p.call("POST", read, map[string]any{}, 200)["value"] != "小满" {
		t.Fatal("stale write")
	}
	in["base"] = 1
	in["value"] = ""
	p.call("POST", send, in, 200)
	got := p.call("POST", read, map[string]any{}, 200)
	if got["version"] != float64(2) || got["value"] != "" {
		t.Fatal("reset lost")
	}
	in["id"] = "85220fcb-bbbe-4acc-a414-c39c0ee8a441"
	in["base"] = 2
	for _, v := range []string{"a\u0081b", strings.Repeat("x", 33)} {
		in["value"] = v
		p.call("POST", send, in, 422)
	}
	in["value"] = strings.Repeat("👨‍👩‍👧‍👦", 32)
	p.call("POST", send, in, 200)
	delete(p.headers, "X-Qinghui-Capabilities")
	p.call("POST", read, map[string]any{}, 403)
}
