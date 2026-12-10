package httpapi

import (
	"context"
	"crypto/subtle"
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/qinghui/tasks-server/internal/store"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)

const adminSessionCookie = "qh_admin_session"

type adminPrincipal struct {
	User    store.User
	Session store.AdminSession
}

type adminPrincipalKey struct{}

func (s *Server) adminLogin(w http.ResponseWriter, r *http.Request) {
	var payload loginRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	email, err := normalizeEmail(payload.Email)
	if err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", err.Error())
		return
	}
	attemptKey := "admin|" + email + "|" + remoteIP(r)
	if !s.loginAllowed(attemptKey) {
		writeError(w, http.StatusTooManyRequests, "RATE_LIMITED", "Too many login attempts; try again later")
		return
	}
	var user store.User
	if err := s.DB.Where("LOWER(email) = ?", email).First(&user).Error; err != nil {
		s.recordLoginFailure(attemptKey)
		if errors.Is(err, gorm.ErrRecordNotFound) {
			writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Invalid email or password")
		} else {
			internalError(w, err)
		}
		return
	}
	if user.Status != "active" {
		writeError(w, http.StatusForbidden, "ACCOUNT_DISABLED", "Account is disabled")
		return
	}
	if user.InstanceRole != store.InstanceRoleAdmin {
		writeError(w, http.StatusForbidden, "FORBIDDEN", "Administrator access is required")
		return
	}
	if bcrypt.CompareHashAndPassword([]byte(user.PasswordHash), []byte(payload.Password)) != nil {
		s.recordLoginFailure(attemptKey)
		writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Invalid email or password")
		return
	}
	now := time.Now().UTC()
	user.LastLoginAt = &now
	user.UpdatedAt = now
	if err := s.DB.Save(&user).Error; err != nil {
		internalError(w, err)
		return
	}
	rawToken, csrfToken, session, err := s.createAdminSession(r, user, now)
	if err != nil {
		internalError(w, err)
		return
	}
	s.clearLoginFailures(attemptKey)
	s.applyAdminPrincipal(r, user, session.ID)
	http.SetCookie(w, s.adminCookie(r, rawToken, session.ExpiresAt))
	writeJSON(w, http.StatusOK, map[string]any{
		"user": map[string]any{
			"id": user.ID, "email": user.Email, "displayName": user.DisplayName,
			"instanceRole": user.InstanceRole,
		},
		"csrfToken": csrfToken,
		"expiresAt": session.ExpiresAt.UTC().Format(time.RFC3339),
	})
}

func (s *Server) adminSession(w http.ResponseWriter, r *http.Request) {
	principal := adminPrincipalFromContext(r.Context())
	if principal == nil {
		writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Administrator session is required")
		return
	}
	csrfToken, err := s.rotateAdminCSRF(principal.Session.ID)
	// Reading the session rotates the CSRF token: the console must use the token
	// from the latest response, and a stale page fails writes instead of reusing
	// a leaked token.
	if err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"user": map[string]any{
			"id": principal.User.ID, "email": principal.User.Email,
			"displayName": principal.User.DisplayName, "instanceRole": principal.User.InstanceRole,
		},
		"csrfToken": csrfToken,
		"expiresAt": principal.Session.ExpiresAt.UTC().Format(time.RFC3339),
	})
}

func (s *Server) adminLogout(w http.ResponseWriter, r *http.Request) {
	principal := adminPrincipalFromContext(r.Context())
	if principal == nil {
		writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Administrator session is required")
		return
	}
	if err := s.DB.Model(&store.AdminSession{}).
		Where("id = ?", principal.Session.ID).
		Update("revoked_at", time.Now().UTC()).Error; err != nil {
		internalError(w, err)
		return
	}
	http.SetCookie(w, &http.Cookie{
		Name: adminSessionCookie, Value: "", Path: "/admin", MaxAge: -1,
		HttpOnly: true, SameSite: http.SameSiteStrictMode, Secure: isSecureRequest(r),
	})
	w.WriteHeader(http.StatusNoContent)
}

// adminAuthenticate guards console APIs with the HttpOnly admin cookie. This is
// deliberately separate from bearer authentication: a leaked mobile token must
// not grant cross-workspace admin access.
func (s *Server) adminAuthenticate(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		cookie, err := r.Cookie(adminSessionCookie)
		if err != nil || strings.TrimSpace(cookie.Value) == "" {
			writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Administrator session is required")
			return
		}
		now := time.Now().UTC()
		var session store.AdminSession
		if err := s.DB.Where(
			"token_hash = ? AND revoked_at IS NULL AND expires_at > ?",
			hashSessionToken(cookie.Value), now,
		).First(&session).Error; err != nil {
			writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Administrator session is expired")
			return
		}
		var user store.User
		if err := s.DB.Where(
			"id = ? AND status = ? AND instance_role = ?",
			session.UserID, "active", store.InstanceRoleAdmin,
		).First(&user).Error; err != nil {
			writeError(w, http.StatusForbidden, "FORBIDDEN", "Administrator access is required")
			return
		}
		if session.LastUsedAt == nil || now.Sub(*session.LastUsedAt) >= time.Minute {
			_ = s.DB.Model(&store.AdminSession{}).Where("id = ?", session.ID).
				Update("last_used_at", now).Error
		}
		principal := &adminPrincipal{User: user, Session: session}
		s.applyAdminPrincipal(r, user, session.ID)
		next.ServeHTTP(w, r.WithContext(context.WithValue(
			r.Context(), adminPrincipalKey{}, principal,
		)))
	})
}

func (s *Server) adminCSRF(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.Method {
		case http.MethodGet, http.MethodHead, http.MethodOptions:
			next.ServeHTTP(w, r)
			return
		}
		principal := adminPrincipalFromContext(r.Context())
		if principal == nil {
			writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Administrator session is required")
			return
		}
		token := strings.TrimSpace(r.Header.Get("X-CSRF-Token"))
		// Hashes are compared in constant time so response timing does not reveal
		// the stored token.
		if token == "" || subtle.ConstantTimeCompare(
			[]byte(hashSessionToken(token)), []byte(principal.Session.CSRFTokenHash),
		) != 1 {
			writeError(w, http.StatusForbidden, "CSRF_INVALID", "Invalid CSRF token")
			return
		}
		next.ServeHTTP(w, r)
	})
}

func (s *Server) createAdminSession(
	r *http.Request, user store.User, now time.Time,
) (string, string, store.AdminSession, error) {
	rawToken, err := newSessionToken()
	if err != nil {
		return "", "", store.AdminSession{}, err
	}
	csrfToken, err := newSessionToken()
	if err != nil {
		return "", "", store.AdminSession{}, err
	}
	hours := s.Config.AdminSessionHours
	if hours <= 0 {
		hours = 12
	}
	session := store.AdminSession{
		ID: newID("adminsession"), UserID: user.ID,
		TokenHash: hashSessionToken(rawToken), CSRFTokenHash: hashSessionToken(csrfToken),
		ExpiresAt:  now.Add(time.Duration(hours) * time.Hour),
		LastUsedAt: &now, CreatedAt: now, UserAgent: boundedHeader(r.UserAgent(), 255),
	}
	if err := s.DB.Create(&session).Error; err != nil {
		return "", "", store.AdminSession{}, err
	}
	return rawToken, csrfToken, session, nil
}

func (s *Server) rotateAdminCSRF(sessionID string) (string, error) {
	token, err := newSessionToken()
	if err != nil {
		return "", err
	}
	if err := s.DB.Model(&store.AdminSession{}).
		Where("id = ?", sessionID).
		Update("csrf_token_hash", hashSessionToken(token)).Error; err != nil {
		return "", err
	}
	return token, nil
}

func (s *Server) adminCookie(r *http.Request, token string, expires time.Time) *http.Cookie {
	// Path /admin and SameSite=Strict keep the console session off API requests
	// and cross-site navigations; Secure follows the request scheme.
	maxAge := int(time.Until(expires).Seconds())
	if maxAge < 0 {
		maxAge = 0
	}
	return &http.Cookie{
		Name: adminSessionCookie, Value: token, Path: "/admin", MaxAge: maxAge,
		Expires: expires, HttpOnly: true, SameSite: http.SameSiteStrictMode,
		Secure: isSecureRequest(r),
	}
}

func adminPrincipalFromContext(ctx context.Context) *adminPrincipal {
	principal, _ := ctx.Value(adminPrincipalKey{}).(*adminPrincipal)
	return principal
}

func isSecureRequest(r *http.Request) bool {
	// TLS termination usually happens at a proxy, so honor the forwarded scheme;
	// only an explicit https marks the cookie Secure.
	if r.TLS != nil {
		return true
	}
	return strings.EqualFold(strings.TrimSpace(r.Header.Get("X-Forwarded-Proto")), "https")
}
