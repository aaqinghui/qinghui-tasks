//go:build filesync

// Opt-in loopback integration: temporary SQLite only, real Flutter client.
// No deployment, real account, production credentials or outside traffic.
// Run with go test -tags=filesync ./internal/httpapi -run TestFileSyncSwitch.
package httpapi

import (
	"os"
	"os/exec"
	"testing"
)

func TestFileSyncSwitch(t *testing.T) {
	api, closeAPI := newTestAPI(t)
	defer closeAPI()
	cmd := exec.Command("flutter", "test", "--no-pub", "-r", "expanded", "test/support/webdav_switch_smoke.dart")
	cmd.Dir = "../../.."
	cmd.Env = append(os.Environ(), "QH_TEST_URL="+api.URL)
	if output, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("Flutter: %v\n%s", err, output)
	} else {
		t.Logf("%s", output)
	}
}
