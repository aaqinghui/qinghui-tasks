//go:build integration

// Exercise the embedded console and both real clients on an isolated loopback
// server. The fixture owns its database and port, so a developer's .env,
// credentials and running instance cannot be used by this test.
package httpapi

import (
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
)

func TestUnifiedRepository(t *testing.T) {
	t.Run("FlutterTagLifecycle", testFlutterTagLifecycle)
	server, closeServer := newTestAPI(t)
	defer closeServer()
	for _, path := range []string{"/health", "/admin/", "/device"} {
		r, err := server.Client().Get(server.URL + path)
		if err != nil {
			t.Fatal(err)
		}
		r.Body.Close()
		if r.StatusCode != http.StatusOK {
			t.Fatalf("%s returned %s", path, r.Status)
		}
	}
	root, err := filepath.Abs("../../..")
	if err != nil {
		t.Fatal(err)
	}
	tmp := t.TempDir()
	cli := filepath.Join(tmp, "qinghui")
	build := exec.Command("go", "build", "-o", cli, "./cmd/qinghui")
	build.Dir = filepath.Join(root, "tools/qinghui-cli")
	if out, err := build.CombinedOutput(); err != nil {
		t.Fatalf("CLI build: %v %s", err, out)
	}
	smoke := exec.Command("dart", "run", "tool/sync_smoke.dart", server.URL)
	smoke.Dir = root
	smoke.Env = append(os.Environ(), "QH_SMOKE_CLI="+cli, "QINGHUI_CONFIG="+filepath.Join(tmp, "cli.json"))
	if out, err := smoke.CombinedOutput(); err != nil {
		t.Fatalf("sync: %v %s", err, out)
	} else {
		t.Log(string(out))
	}
	controller := exec.Command("flutter", "test", "--no-pub", "--reporter", "expanded", "test/integration/statistics_sync_smoke.dart")
	controller.Dir = root
	controller.Env = append(os.Environ(), "QH_TEST_SERVER="+server.URL)
	if out, err := controller.CombinedOutput(); err != nil {
		t.Fatalf("statistics controller: %v %s", err, out)
	} else {
		t.Log(string(out))
	}
}

func testFlutterTagLifecycle(t *testing.T) {
	server, finish := newTestAPI(t)
	defer finish()
	if !strings.HasPrefix(server.URL, "http://127.0.0.1:") {
		t.Fatal("expected loopback")
	}
	cmd := exec.Command("flutter", "--no-version-check", "test", "--no-pub", "-r", "expanded", "--dart-define=QH_TEST_SERVER="+server.URL, "test/support/http_tag_lifecycle.dart")
	cmd.Dir = "../../.."
	cmd.Env = []string{"PATH=" + os.Getenv("PATH"), "HOME=" + os.Getenv("HOME"), "NO_PROXY=127.0.0.1", "FLUTTER_SUPPRESS_ANALYTICS=true", "DART_SUPPRESS_ANALYTICS=true", "CI=true", "PUB_HOSTED_URL=https://pub.dev"}
	out, err := cmd.CombinedOutput()
	t.Log(string(out))
	if err != nil {
		t.Fatal(err)
	}
}
