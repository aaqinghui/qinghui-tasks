// Package httpapi exposes the Qinghui Tasks HTTP API, the sync protocol and the
// instance-admin API. Business handlers act on the workspace carried by the
// authenticated session principal; no handler may trust a workspace ID from
// request input. Synced task and organizer writes bump Workspace.Revision and
// append a SyncChange in the same transaction, so pull cursors and mobile state
// stay consistent. External-calendar and admin writes do not enter that stream.
package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"strings"
	"time"

	"github.com/qinghui/tasks-server/internal/adminui"
	"github.com/qinghui/tasks-server/internal/config"
	"github.com/qinghui/tasks-server/internal/external"
	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
)

// Server carries the shared dependencies of every handler. Construct it through
// New so auth state and middleware are wired; tests may build it directly.
type Server struct {
	DB       *gorm.DB
	Config   config.Config
	External *external.Manager
	auth     *authState
}

// New builds the complete handler chain: routing, audit, request state, security
// headers and panic recovery. Middleware order matters because the audit
// middleware reads the request state and the error header written by handlers.
func New(db *gorm.DB, cfg config.Config, manager *external.Manager) http.Handler {
	server := &Server{DB: db, Config: cfg, External: manager, auth: newAuthState()}
	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", server.health)
	mux.HandleFunc("POST /v1/auth/register", server.register)
	mux.HandleFunc("POST /v1/auth/login", server.login)
	mux.HandleFunc("POST /v1/auth/device/start", server.deviceAuthStart)
	mux.HandleFunc("POST /v1/auth/device/approve", server.deviceAuthApprove)
	mux.HandleFunc("POST /v1/auth/device/token", server.deviceAuthToken)
	mux.Handle("POST /v1/auth/logout", server.authenticate(http.HandlerFunc(server.logout)))
	mux.Handle("POST /v1/auth/change-password", server.authenticate(http.HandlerFunc(server.changePassword)))
	mux.Handle("GET /v1/me/matrix-rules", server.authenticate(http.HandlerFunc(server.matrixRules)))
	mux.Handle("PUT /v1/me/matrix-rules", server.authenticate(http.HandlerFunc(server.matrixRules)))
	mux.Handle("GET /v1/me", server.authenticate(http.HandlerFunc(server.me)))
	mux.Handle("GET /v1/metadata", server.authenticate(http.HandlerFunc(server.metadata)))
	mux.Handle("POST /v1/history/push", server.authenticate(http.HandlerFunc(server.pushHistory)))
	mux.Handle("POST /v1/history/stage", server.authenticate(http.HandlerFunc(server.stageHistory)))
	mux.Handle("POST /v1/history/pull", server.authenticate(http.HandlerFunc(server.pullHistory)))
	mux.Handle("POST /v1/projects", server.authenticate(http.HandlerFunc(server.writeProject)))
	mux.Handle("PATCH /v1/projects/{id}", server.authenticate(http.HandlerFunc(server.writeProject)))
	mux.Handle("GET /v1/organizer/changes", server.authenticate(http.HandlerFunc(server.organizerChanges)))
	mux.Handle("PUT /v1/organizer/{kind}/{id}", server.authenticate(http.HandlerFunc(server.writeOrganizer)))
	mux.Handle("POST /v1/filters/sync", server.authenticate(http.HandlerFunc(server.syncFilters)))
	mux.Handle("GET /v1/tasks", server.authenticate(http.HandlerFunc(server.listTasks)))
	mux.Handle("GET /v1/tasks/{id}", server.authenticate(http.HandlerFunc(server.taskDetail)))
	mux.Handle("POST /v1/tasks", server.authenticate(http.HandlerFunc(server.createTask)))
	mux.Handle("PATCH /v1/tasks/{id}", server.authenticate(http.HandlerFunc(server.patchTask)))
	mux.Handle("POST /v1/tasks/{id}/complete", server.authenticate(http.HandlerFunc(server.completeTask)))
	mux.Handle("POST /v1/tasks/{id}/move", server.authenticate(http.HandlerFunc(server.moveTask)))
	mux.Handle("POST /v1/tasks/{id}/restore", server.authenticate(http.HandlerFunc(server.restoreTask)))
	mux.Handle("POST /v1/tasks/{id}/purge", server.authenticate(http.HandlerFunc(server.purgeTask)))
	mux.Handle("DELETE /v1/tasks/{id}", server.authenticate(http.HandlerFunc(server.deleteTask)))
	mux.Handle("POST /v1/preferences/profile/pull", server.authenticate(http.HandlerFunc(server.pullProfile)))
	mux.Handle("POST /v1/preferences/profile/push", server.authenticate(http.HandlerFunc(server.pushProfile)))
	mux.Handle("POST /v1/navigation/{action}", server.authenticate(http.HandlerFunc(server.navigation)))
	mux.Handle("POST /v1/habits/{group}/pull", server.authenticate(http.HandlerFunc(server.habitPull)))
	mux.Handle("POST /v1/habits/{group}/push", server.authenticate(http.HandlerFunc(server.habitPush)))
	mux.Handle("POST /v1/sync/pull", server.authenticate(http.HandlerFunc(server.syncPull)))
	mux.Handle("POST /v1/sync/push", server.authenticate(http.HandlerFunc(server.syncPush)))
	mux.Handle("POST /v1/agent/commands", server.authenticate(http.HandlerFunc(server.agentCommand)))
	mux.Handle("GET /v1/file-calendars", server.authenticate(http.HandlerFunc(server.fileCalendars)))
	mux.Handle("GET /v1/file-calendars/{id}", server.authenticate(http.HandlerFunc(server.fileCalendars)))
	mux.Handle("PUT /v1/file-calendars/{id}", server.authenticate(http.HandlerFunc(server.fileCalendars)))
	mux.Handle("GET /v1/external-calendars", server.authenticate(http.HandlerFunc(server.listExternalSubscriptions)))
	mux.Handle("POST /v1/external-calendars", server.authenticate(http.HandlerFunc(server.createExternalSubscription)))
	mux.Handle("PATCH /v1/external-calendars/{id}", server.authenticate(http.HandlerFunc(server.patchExternalSubscription)))
	mux.Handle("DELETE /v1/external-calendars/{id}", server.authenticate(http.HandlerFunc(server.deleteExternalSubscription)))
	mux.Handle("POST /v1/external-calendars/{id}/refresh", server.authenticate(http.HandlerFunc(server.refreshExternalSubscription)))
	mux.Handle("PATCH /v1/external-calendars/{id}/calendars/{calendarID}", server.authenticate(http.HandlerFunc(server.patchExternalCalendar)))
	mux.Handle("GET /v1/external-events", server.authenticate(http.HandlerFunc(server.listExternalEvents)))
	mux.HandleFunc("POST /admin/api/v1/auth/login", server.adminLogin)
	mux.Handle("GET /admin/api/v1/auth/session", server.adminAuthenticate(http.HandlerFunc(server.adminSession)))
	mux.Handle("POST /admin/api/v1/auth/logout", server.adminAuthenticate(
		server.adminCSRF(http.HandlerFunc(server.adminLogout)),
	))
	mux.Handle("GET /admin/api/v1/overview", server.adminAuthenticate(
		http.HandlerFunc(server.adminOverview),
	))
	mux.Handle("GET /admin/api/v1/users", server.adminAuthenticate(
		http.HandlerFunc(server.adminUsers),
	))
	mux.Handle("GET /admin/api/v1/users/{id}", server.adminAuthenticate(
		http.HandlerFunc(server.adminUserDetail),
	))
	mux.Handle("GET /admin/api/v1/cli-invocations", server.adminAuthenticate(
		http.HandlerFunc(server.adminCLIInvocations),
	))
	mux.Handle("GET /admin/api/v1/meta/filters", server.adminAuthenticate(
		http.HandlerFunc(server.adminMetaFilters),
	))
	adminUI := adminui.Handler()
	deviceUI := adminui.DeviceHandler()
	mux.Handle("GET /admin", adminUI)
	mux.Handle("GET /admin/", adminUI)
	mux.Handle("GET /device", deviceUI)
	mux.Handle("GET /device/", deviceUI)
	handler := server.auditMiddleware(mux)
	handler = requestStateMiddleware(handler)
	handler = securityHeadersMiddleware(handler)
	return recoverMiddleware(handler)
}

func (s *Server) health(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

type statusRecorder struct {
	http.ResponseWriter
	status      int
	bytes       int64
	wroteHeader bool
}

func (r *statusRecorder) WriteHeader(status int) {
	if r.wroteHeader {
		return
	}
	r.wroteHeader = true
	r.status = status
	r.ResponseWriter.WriteHeader(status)
}

func (r *statusRecorder) Write(data []byte) (int, error) {
	if !r.wroteHeader {
		r.WriteHeader(http.StatusOK)
	}
	n, err := r.ResponseWriter.Write(data)
	r.bytes += int64(n)
	return n, err
}

func (r *statusRecorder) Flush() {
	if flusher, ok := r.ResponseWriter.(http.Flusher); ok {
		flusher.Flush()
	}
}

func securityHeadersMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("X-Frame-Options", "DENY")
		w.Header().Set("Referrer-Policy", "no-referrer")
		w.Header().Set("X-Robots-Tag", "noindex")
		w.Header().Set("Content-Security-Policy",
			"default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; "+
				"img-src 'self' data:; font-src 'self' data:; connect-src 'self'; "+
				"frame-ancestors 'none'; base-uri 'self'; form-action 'self'")
		next.ServeHTTP(w, r)
	})
}

func writeError(w http.ResponseWriter, status int, code, message string) {
	// The code is mirrored in a response header so auditMiddleware can record it
	// after the handler returns without parsing the response body.
	w.Header().Set("X-Qinghui-Error-Code", code)
	payload := map[string]string{"code": code, "message": message}
	if requestID := w.Header().Get("X-Request-Id"); requestID != "" {
		payload["requestId"] = requestID
	}
	writeJSON(w, status, map[string]any{"error": payload})
}

func (s *Server) auditMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		recorder := &statusRecorder{ResponseWriter: w, status: http.StatusOK}
		next.ServeHTTP(recorder, r)
		state := requestStateFromContext(r.Context())
		if state == nil || !auditablePath(r.URL.Path) {
			return
		}
		route := state.Route
		if route == "" {
			route = r.Pattern
		}
		if route == "" {
			route = r.Method + " " + r.URL.Path
		}
		errorCode := recorder.Header().Get("X-Qinghui-Error-Code")
		kind := normalizedClientKind(state.ClientKind)
		if kind == "" {
			kind = "unknown"
		}
		event := store.AuditEvent{
			ID:                 newID("audit"),
			RequestID:          state.RequestID,
			OccurredAt:         start.UTC(),
			OccurredDate:       start.In(s.Config.Timezone).Format("2006-01-02"),
			UserID:             state.UserID,
			WorkspaceID:        state.WorkspaceID,
			SessionID:          state.SessionID,
			ClientKind:         kind,
			ClientVersion:      boundedHeader(state.ClientVersion, 32),
			Command:            normalizedCommand(state.Command),
			Method:             r.Method,
			Route:              boundedHeader(route, 160),
			StatusCode:         recorder.status,
			ErrorCode:          boundedHeader(errorCode, 32),
			DurationMs:         time.Since(start).Milliseconds(),
			DeviceID:           boundedHeader(state.DeviceID, 128),
			IdempotencyKeyHash: hashOptionalKey(r.Header.Get("Idempotency-Key")),
		}
		log.Printf("%s %s %d %s request_id=%s", r.Method, r.URL.Path, recorder.status,
			time.Since(start).Round(time.Millisecond), state.RequestID)
		// Audit writes use a short independent timeout: a slow audit table must
		// not fail or delay the business response, so errors are only logged.
		ctx, cancel := context.WithTimeout(context.Background(), time.Second)
		defer cancel()
		if err := s.DB.WithContext(ctx).Create(&event).Error; err != nil {
			log.Printf("audit write failed request_id=%s: %v", state.RequestID, err)
		}
	})
}

func (s *Server) applyRequestPrincipal(r *http.Request, user store.User, workspace store.Workspace, sessionID string) {
	state := requestStateFromContext(r.Context())
	if state == nil {
		return
	}
	// The principal is copied into the audit state so auditMiddleware can record
	// it without another database lookup.
	state.UserID = user.ID
	state.WorkspaceID = workspace.ID
	state.SessionID = sessionID
	if state.ClientKind == "" {
		state.ClientKind = clientKind(r)
	}
}

func (s *Server) applyAdminPrincipal(r *http.Request, user store.User, sessionID string) {
	state := requestStateFromContext(r.Context())
	if state == nil {
		return
	}
	state.UserID = user.ID
	state.SessionID = sessionID
	state.ClientKind = "admin"
}

// StartAuditCleanup runs audit retention in the background until ctx is done.
// The entrypoint starts it alongside the HTTP server.
func StartAuditCleanup(ctx context.Context, db *gorm.DB, cfg config.Config) {
	(&Server{DB: db, Config: cfg}).runAuditCleanup(ctx)
}

func (s *Server) runAuditCleanup(ctx context.Context) {
	cleanup := func() {
		// Retention is enforced with a hard delete; audit events are not part of
		// the sync oplog or any user-visible history.
		cutoff := time.Now().Add(-time.Duration(s.Config.AuditRetentionDays) * 24 * time.Hour)
		result := s.DB.Where("occurred_at < ?", cutoff).Delete(&store.AuditEvent{})
		if result.Error != nil {
			log.Printf("audit cleanup failed: %v", result.Error)
		} else if result.RowsAffected > 0 {
			log.Printf("audit cleanup removed %d expired events", result.RowsAffected)
		}
	}
	cleanup()
	ticker := time.NewTicker(time.Hour)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			cleanup()
		}
	}
}

func auditablePath(path string) bool {
	return strings.HasPrefix(path, "/v1/") || strings.HasPrefix(path, "/admin/api/")
}

func normalizedClientKind(value string) string {
	value = strings.ToLower(strings.TrimSpace(value))
	switch value {
	case "cli", "android", "harmony", "ios", "admin", "web":
		return value
	default:
		return ""
	}
}

func normalizedCommand(value string) string {
	value = strings.TrimSpace(value)
	for _, char := range value {
		if (char >= 'a' && char <= 'z') || (char >= '0' && char <= '9') ||
			char == '.' || char == '-' || char == '_' {
			continue
		}
		return ""
	}
	if len(value) > 48 {
		return ""
	}
	return value
}

func boundedHeader(value string, max int) string {
	value = strings.TrimSpace(value)
	if len(value) > max {
		return value[:max]
	}
	return value
}

func hashOptionalKey(value string) string {
	value = strings.TrimSpace(value)
	if value == "" {
		return ""
	}
	return hashSessionToken(value)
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

// decodeOptionalJSON accepts an empty body for endpoints whose request fields
// are all optional, such as restore and purge version hints.
func decodeOptionalJSON(w http.ResponseWriter, r *http.Request, target any) bool {
	body := http.MaxBytesReader(w, r.Body, 4<<20)
	defer body.Close()
	raw, err := io.ReadAll(body)
	if err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Request validation failed")
		return false
	}
	if len(strings.TrimSpace(string(raw))) == 0 {
		return true
	}
	if !json.Valid(raw) {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Request validation failed")
		return false
	}
	if err := json.Unmarshal(raw, target); err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Request validation failed")
		return false
	}
	return true
}

func decodeRawJSON(w http.ResponseWriter, r *http.Request) (json.RawMessage, bool) {
	// 4 MiB bounds request memory; a larger body fails as validation instead of
	// exhausting the server.
	body := http.MaxBytesReader(w, r.Body, 4<<20)
	defer body.Close()
	raw, err := io.ReadAll(body)
	var tooLarge *http.MaxBytesError
	if errors.As(err, &tooLarge) && r.URL.Path == "/v1/sync/push" {
		writeError(w, http.StatusRequestEntityTooLarge, "REQUEST_TOO_LARGE", "Task request exceeds 4 MiB")
		return nil, false
	}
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

func internalError(w http.ResponseWriter, err error) {
	if errors.Is(err, gorm.ErrRecordNotFound) {
		writeError(w, http.StatusNotFound, "NOT_FOUND", "Resource not found")
		return
	}
	log.Printf("request failed: %v", err)
	writeError(w, http.StatusInternalServerError, "INTERNAL", "Internal server error")
}

func writeValidationOrInvariant(w http.ResponseWriter, err error) {
	// VALIDATION and INVARIANT are stable codes consumed by the CLI and both
	// mobile clients; changing them breaks error mapping, not just wording.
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
