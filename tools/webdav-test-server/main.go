// Isolated, in-memory, loopback-only DAV server for tool/webdav_tls_smoke_test.dart.
// The temporary test client explicitly trusts the httptest certificate. The
// production transport keeps its normal trust store and redirect policy.
package main

import (
	"encoding/json"
	"encoding/pem"
	"golang.org/x/net/webdav"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
)

func main() {
	dav := &webdav.Handler{Prefix: "/files", FileSystem: webdav.NewMemFS(), LockSystem: webdav.NewMemLS()}
	s := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		user, password, ok := r.BasicAuth()
		if !ok || user != "fixture" || password != "test only" {
			http.Error(w, "authentication required", 401)
			return
		}
		dav.ServeHTTP(w, r)
	}))
	defer s.Close()
	cert := pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: s.Certificate().Raw})
	if err := json.NewEncoder(os.Stdout).Encode(map[string]string{"url": s.URL + "/files/", "certificate": string(cert)}); err != nil {
		panic(err)
	}
	_, _ = io.Copy(io.Discard, os.Stdin)
}
