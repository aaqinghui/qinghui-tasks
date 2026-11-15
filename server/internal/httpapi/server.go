package httpapi

import (
	"crypto/subtle"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"strings"
	"time"

	"github.com/qinghui/tasks-server/internal/config"
	"github.com/qinghui/tasks-server/internal/external"
	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
)

type Server struct {
	DB       *gorm.DB
	Config   config.Config
	External *external.Manager
}

func New(db *gorm.DB, cfg config.Config, manager *external.Manager) http.Handler {
	server := &Server{DB: db, Config: cfg, External: manager}
	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", server.health)
	mux.Handle("GET /v1/me", server.auth(http.HandlerFunc(server.me)))
	mux.Handle("GET /v1/metadata", server.auth(http.HandlerFunc(server.metadata)))
	mux.Handle("POST /v1/filters/sync", server.auth(http.HandlerFunc(server.syncFilters)))
	mux.Handle("GET /v1/tasks", server.auth(http.HandlerFunc(server.listTasks)))
	mux.Handle("GET /v1/tasks/{id}", server.auth(http.HandlerFunc(server.taskDetail)))
	mux.Handle("POST /v1/tasks", server.auth(http.HandlerFunc(server.createTask)))
	mux.Handle("PATCH /v1/tasks/{id}", server.auth(http.HandlerFunc(server.patchTask)))
	mux.Handle("POST /v1/tasks/{id}/complete", server.auth(http.HandlerFunc(server.completeTask)))
	mux.Handle("POST /v1/tasks/{id}/move", server.auth(http.HandlerFunc(server.moveTask)))
	mux.Handle("DELETE /v1/tasks/{id}", server.auth(http.HandlerFunc(server.deleteTask)))
	mux.Handle("POST /v1/sync/pull", server.auth(http.HandlerFunc(server.syncPull)))
	mux.Handle("POST /v1/sync/push", server.auth(http.HandlerFunc(server.syncPush)))
	mux.Handle("POST /v1/agent/commands", server.auth(http.HandlerFunc(server.agentCommand)))
	mux.Handle("GET /v1/external-calendars", server.auth(http.HandlerFunc(server.listExternalSubscriptions)))
	mux.Handle("POST /v1/external-calendars", server.auth(http.HandlerFunc(server.createExternalSubscription)))
	mux.Handle("PATCH /v1/external-calendars/{id}", server.auth(http.HandlerFunc(server.patchExternalSubscription)))
	mux.Handle("DELETE /v1/external-calendars/{id}", server.auth(http.HandlerFunc(server.deleteExternalSubscription)))
	mux.Handle("POST /v1/external-calendars/{id}/refresh", server.auth(http.HandlerFunc(server.refreshExternalSubscription)))
	mux.Handle("PATCH /v1/external-calendars/{id}/calendars/{calendarID}", server.auth(http.HandlerFunc(server.patchExternalCalendar)))
	mux.Handle("GET /v1/external-events", server.auth(http.HandlerFunc(server.listExternalEvents)))
	return recoverMiddleware(requestLogMiddleware(mux))
}

func (s *Server) health(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

func (s *Server) auth(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		header := strings.TrimSpace(r.Header.Get("Authorization"))
		supplied := ""
		if strings.HasPrefix(strings.ToLower(header), "bearer ") {
			supplied = strings.TrimSpace(header[len("bearer "):])
		}
		if supplied == "" || subtle.ConstantTimeCompare([]byte(supplied), []byte(s.Config.APIToken)) != 1 {
			w.Header().Set("WWW-Authenticate", "Bearer")
			writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Invalid or missing bearer token")
			return
		}
		next.ServeHTTP(w, r)
	})
}

func requestLogMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		log.Printf("BEGIN %s %s", r.Method, r.URL.Path)
		recorder := &statusRecorder{ResponseWriter: w, status: http.StatusOK}
		next.ServeHTTP(recorder, r)
		log.Printf("%s %s %d %s", r.Method, r.URL.Path, recorder.status, time.Since(start).Round(time.Millisecond))
	})
}

type statusRecorder struct {
	http.ResponseWriter
	status int
}

func (r *statusRecorder) WriteHeader(status int) {
	r.status = status
	r.ResponseWriter.WriteHeader(status)
}

func (r *statusRecorder) Write(data []byte) (int, error) {
	return r.ResponseWriter.Write(data)
}

func recoverMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		defer func() {
			if recovered := recover(); recovered != nil {
				log.Printf("panic: %v", recovered)
				writeError(w, http.StatusInternalServerError, "INTERNAL", "Internal server error")
			}
		}()
		next.ServeHTTP(w, r)
	})
}

func decodeJSON(w http.ResponseWriter, r *http.Request, target any) bool {
	raw, ok := decodeRawJSON(w, r)
	if !ok {
		return false
	}
	if err := json.Unmarshal(raw, target); err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Request validation failed")
		return false
	}
	return true
}

func decodeRawJSON(w http.ResponseWriter, r *http.Request) (json.RawMessage, bool) {
	body := http.MaxBytesReader(w, r.Body, 4<<20)
	defer body.Close()
	raw, err := io.ReadAll(body)
	if err != nil || len(raw) == 0 || !json.Valid(raw) {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Request validation failed")
		return nil, false
	}
	return raw, true
}

func writeJSON(w http.ResponseWriter, status int, value any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	if status != http.StatusNoContent {
		_ = json.NewEncoder(w).Encode(value)
	}
}

func writeError(w http.ResponseWriter, status int, code, message string) {
	writeJSON(w, status, map[string]any{
		"error": map[string]string{"code": code, "message": message},
	})
}

func internalError(w http.ResponseWriter, err error) {
	if errors.Is(err, gorm.ErrRecordNotFound) {
		writeError(w, http.StatusNotFound, "NOT_FOUND", "Resource not found")
		return
	}
	log.Printf("request failed: %v", err)
	writeError(w, http.StatusInternalServerError, "INTERNAL", "Internal server error")
}

func writeValidationOrInvariant(w http.ResponseWriter, err error) {
	code := "VALIDATION"
	message := err.Error()
	if errors.Is(err, errInvariant) {
		code = "INVARIANT"
		message = strings.TrimSpace(strings.TrimPrefix(message, errInvariant.Error()+":"))
	}
	writeError(w, http.StatusBadRequest, code, message)
}

func requiredID(r *http.Request, name string) (string, error) {
	value := strings.TrimSpace(r.PathValue(name))
	if value == "" {
		return "", fmt.Errorf("missing %s", name)
	}
	return value, nil
}

type storeDateString = store.DateString
type storeClockString = store.ClockString
