package adminui

import (
	"embed"
	"io/fs"
	"net/http"
	"strings"
)

//go:embed all:dist
var assets embed.FS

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
