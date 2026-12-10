// Package adminui serves the embedded React admin console and the device-login
// page. The UI is a build artifact under dist; when it has not been built, the
// handlers return 503 instead of a blank page.
package adminui

import (
	"embed"
	"io/fs"
	"net/http"
	"strings"
)

//go:embed all:dist
var assets embed.FS

// Handler serves the console under /admin/. Hashed assets are cached
// immutably; every other path falls back to index.html for client-side routing.
func Handler() http.Handler {
	root, err := fs.Sub(assets, "dist")
	if err != nil {
		return http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
			http.Error(w, "admin UI is unavailable", http.StatusServiceUnavailable)
		})
	}
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/admin" {
			http.Redirect(w, r, "/admin/", http.StatusPermanentRedirect)
			return
		}
		requestPath := strings.TrimPrefix(r.URL.Path, "/admin")
		if requestPath == "" || requestPath == "/" {
			serveIndex(w, r, root)
			return
		}
		if !strings.HasPrefix(requestPath, "/") {
			requestPath = "/" + requestPath
		}
		if strings.HasPrefix(requestPath, "/assets/") {
			w.Header().Set("Cache-Control", "public, max-age=31536000, immutable")
			http.FileServer(http.FS(root)).ServeHTTP(w, withPath(r, requestPath))
			return
		}
		serveIndex(w, r, root)
	})
}

// DeviceHandler serves the device-login page. Any path returns the app shell;
// the page reads the one-time user code from its query string.
func DeviceHandler() http.Handler {
	root, err := fs.Sub(assets, "dist")
	if err != nil {
		return http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
			http.Error(w, "admin UI is unavailable", http.StatusServiceUnavailable)
		})
	}
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		serveIndex(w, r, root)
	})
}

func serveIndex(w http.ResponseWriter, r *http.Request, root fs.FS) {
	// index.html is never cached so a redeploy is picked up immediately.
	raw, err := fs.ReadFile(root, "index.html")
	if err != nil {
		http.Error(w, "admin UI is not built", http.StatusServiceUnavailable)
		return
	}
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Cache-Control", "no-cache")
	_, _ = w.Write(raw)
}

func withPath(r *http.Request, pathValue string) *http.Request {
	clone := r.Clone(r.Context())
	clone.URL.Path = pathValue
	clone.URL.RawPath = pathValue
	return clone
}
