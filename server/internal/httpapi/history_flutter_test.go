//go:build integration

// Exercise the real Flutter HTTP client against an isolated Go workspace.
// httptest selects a loopback port and newTestAPI creates a temporary DB.
// No production endpoint, external user or persistent credential is used.
package httpapi

import (
	"os/exec"
	"testing"
)

func TestHistoryFlutterRoundTrip(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	cmd := exec.Command("flutter", "test", "--no-pub", "--dart-define=QH_HISTORY_TEST_SERVER="+server.URL, "tool/history_http_test.dart", "-r", "expanded")
	cmd.Dir = "../../.."
	output, err := cmd.CombinedOutput()
	if err != nil {
		t.Fatalf("Flutter roundtrip: %v\n%s", err, output)
	}
	t.Logf("%s", output)
}
