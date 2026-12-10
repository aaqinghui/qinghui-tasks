package httpapi

import (
	"context"
	"net/http"
	"strings"
)

type requestState struct {
	RequestID     string
	Route         string
	UserID        string
	WorkspaceID   string
	SessionID     string
	ClientKind    string
	ClientVersion string
	Command       string
	DeviceID      string
}

type requestStateKey struct{}

// requestStateMiddleware captures the request ID and client metadata used by
// audit. The ID is echoed in X-Request-Id so a user can quote it when reporting
// a failure; caller-supplied values are accepted only after sanitizing.
func requestStateMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		requestID := sanitizeRequestID(r.Header.Get("X-Request-Id"))
		if requestID == "" {
			requestID = newID("req")
		}
		w.Header().Set("X-Request-Id", requestID)
		state := &requestState{
			RequestID:     requestID,
			ClientKind:    normalizedClientKind(r.Header.Get("X-Qinghui-Client")),
			ClientVersion: boundedHeader(r.Header.Get("X-Qinghui-Version"), 32),
			Command:       boundedHeader(r.Header.Get("X-Qinghui-Command"), 48),
			DeviceID:      boundedHeader(r.Header.Get("X-Device-Id"), 128),
		}
		next.ServeHTTP(w, r.WithContext(context.WithValue(r.Context(), requestStateKey{}, state)))
	})
}

func requestStateFromContext(ctx context.Context) *requestState {
	state, _ := ctx.Value(requestStateKey{}).(*requestState)
	return state
}

func clientKind(r *http.Request) string {
	kind := normalizedClientKind(r.Header.Get("X-Qinghui-Client"))
	if kind != "" {
		return kind
	}
	return "unknown"
}

func sanitizeRequestID(value string) string {
	// Only a bounded token is accepted so a request ID cannot inject newlines into
	// logs or response headers.
	value = strings.TrimSpace(value)
	if value == "" || len(value) > 96 {
		return ""
	}
	for _, char := range value {
		if (char >= 'a' && char <= 'z') || (char >= 'A' && char <= 'Z') ||
			(char >= '0' && char <= '9') || char == '-' || char == '_' ||
			char == '.' || char == ':' {
			continue
		}
		return ""
	}
	return value
}
