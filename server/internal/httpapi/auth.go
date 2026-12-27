// Account and session lifecycle: registration, login, logout, password change
// and the bearer-token middleware. Only the SHA-256 hash of a session token is
// stored, so the raw token is returned once and never recoverable. The
// middleware resolves the user, workspace membership and workspace, which is
// what makes requestWorkspace trustworthy downstream.

package httpapi

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"net/http"
	"net/mail"
	"strings"
	"sync"
	"time"

	"github.com/qinghui/tasks-server/internal/store"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)

type requestPrincipal struct {
	User       store.User
	Workspace  store.Workspace
	Membership store.WorkspaceMember
	Session    store.AuthSession
}

type principalContextKey struct{}

type loginAttemptWindow struct {
	Times []time.Time
}

type authState struct {
	mu            sync.Mutex
	registerMu    sync.Mutex
	loginAttempts map[string]loginAttemptWindow
}

func newAuthState() *authState {
	return &authState{loginAttempts: map[string]loginAttemptWindow{}}
}

func (s *Server) register(w http.ResponseWriter, r *http.Request) {
	var payload registerRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	s.auth.registerMu.Lock()
	// Registration is serialized within this process so two concurrent first
	// users cannot both see an empty user table and both become instance admin.
	defer s.auth.registerMu.Unlock()
	email, err := normalizeEmail(payload.Email)
	if err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", err.Error())
		return
	}
	password := payload.Password
	if len(password) < 8 || len(password) > 72 {
		writeError(w, http.StatusBadRequest, "VALIDATION", "password must contain 8 to 72 characters")
		return
	}
	displayName := strings.TrimSpace(payload.DisplayName)
	if displayName == "" {
		displayName = strings.Split(email, "@")[0]
	}
	if len([]rune(displayName)) > 120 {
		writeError(w, http.StatusBadRequest, "VALIDATION", "displayName is too long")
		return
	}
	// Cost 12 is the contract for new hashes; changing it should come with a
	// rehash plan so verification cost stays uniform across accounts.
	hash, err := bcrypt.GenerateFromPassword([]byte(password), 12)
	if err != nil {
		internalError(w, err)
		return
	}

	now := time.Now().UTC()
	deviceID := deviceID(r)
	deviceName := strings.TrimSpace(payload.DeviceName)
	if deviceName == "" {
		deviceName = "API device"
	}
	var user store.User
	var workspace store.Workspace
	var rawToken string
	err = s.DB.Transaction(func(tx *gorm.DB) error {
		var count int64
		if err := tx.Model(&store.User{}).Count(&count).Error; err != nil {
			return err
		}
		if count > 0 && !s.Config.AllowRegistration {
			return errRegistrationClosed
		}
		var duplicate store.User
		findErr := tx.Where("LOWER(email) = ?", email).First(&duplicate).Error
		if findErr == nil {
			return errEmailExists
		}
		if !errors.Is(findErr, gorm.ErrRecordNotFound) {
			return findErr
		}
		user = store.User{
			ID: newID("user"), Email: email, DisplayName: displayName,
			PasswordHash: string(hash), Status: "active", InstanceRole: store.InstanceRoleUser,
			LastLoginAt: &now, CreatedAt: now, UpdatedAt: now,
		}
		if count == 0 {
			user.InstanceRole = store.InstanceRoleAdmin
		}
		if err := tx.Create(&user).Error; err != nil {
			return err
		}

		if count == 0 {
			var existing store.Workspace
			existingErr := tx.Where("id = ?", s.Config.WorkspaceID).First(&existing).Error
			if existingErr == nil {
				owner := user.ID
				existing.OwnerUserID = &owner
				existing.UpdatedAt = now
				if err := tx.Save(&existing).Error; err != nil {
					return err
				}
				workspace = existing
			} else if !errors.Is(existingErr, gorm.ErrRecordNotFound) {
				return existingErr
			}
		}
		if workspace.ID == "" {
			var createErr error
			workspace, createErr = s.createWorkspaceTx(tx, "", user.ID, displayName+" 的清辉清单", now)
			if createErr != nil {
				return createErr
			}
		}
		member := store.WorkspaceMember{
			WorkspaceID: workspace.ID, UserID: user.ID, Role: "owner",
			CreatedAt: now, UpdatedAt: now,
		}
		if err := tx.Create(&member).Error; err != nil {
			return err
		}
		var sessionErr error
		rawToken, _, sessionErr = s.createSessionTx(tx, user, workspace, deviceID, deviceName, now)
		return sessionErr
	})
	if err != nil {
		switch {
		case errors.Is(err, errRegistrationClosed):
			writeError(w, http.StatusForbidden, "REGISTRATION_CLOSED", "Registration is disabled")
		case errors.Is(err, errEmailExists):
			writeError(w, http.StatusConflict, "EMAIL_EXISTS", "Email is already registered")
		default:
			internalError(w, err)
		}
		return
	}
	s.applyRequestPrincipal(r, user, workspace, "")
	s.writeAuthResponse(w, http.StatusCreated, user, workspace, rawToken, now)
}

func (s *Server) login(w http.ResponseWriter, r *http.Request) {
	var payload loginRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	email, err := normalizeEmail(payload.Email)
	if err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", err.Error())
		return
	}
	attemptKey := email + "|" + remoteIP(r)
	// Failed logins are counted per email and source address for five minutes,
	// which slows password guessing without locking out other clients.
	if !s.loginAllowed(attemptKey) {
		writeError(w, http.StatusTooManyRequests, "RATE_LIMITED", "Too many login attempts; try again later")
		return
	}
	var user store.User
	if err := s.DB.Where("LOWER(email) = ?", email).First(&user).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			s.recordLoginFailure(attemptKey)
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
	if bcrypt.CompareHashAndPassword([]byte(user.PasswordHash), []byte(payload.Password)) != nil {
		s.recordLoginFailure(attemptKey)
		writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Invalid email or password")
		return
	}
	var member store.WorkspaceMember
	if err := s.DB.Where("user_id = ?", user.ID).Order("created_at").First(&member).Error; err != nil {
		internalError(w, err)
		return
	}
	var workspace store.Workspace
	if err := s.DB.Where("id = ?", member.WorkspaceID).First(&workspace).Error; err != nil {
		internalError(w, err)
		return
	}
	now := time.Now().UTC()
	user.LastLoginAt = &now
	user.UpdatedAt = now
	if err := s.DB.Save(&user).Error; err != nil {
		internalError(w, err)
		return
	}
	deviceName := strings.TrimSpace(payload.DeviceName)
	if deviceName == "" {
		deviceName = "API device"
	}
	rawToken, _, err := s.createSessionTx(s.DB, user, workspace, deviceID(r), deviceName, now)
	if err != nil {
		internalError(w, err)
		return
	}
	s.clearLoginFailures(attemptKey)
	s.applyRequestPrincipal(r, user, workspace, "")
	s.writeAuthResponse(w, http.StatusOK, user, workspace, rawToken, now)
}

func (s *Server) logout(w http.ResponseWriter, r *http.Request) {
	principal := principalFromContext(r.Context())
	if principal == nil {
		writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Authentication required")
		return
	}
	now := time.Now().UTC()
	if err := s.DB.Model(&store.AuthSession{}).
		Where("id = ?", principal.Session.ID).
		Updates(map[string]any{"revoked_at": now}).Error; err != nil {
		internalError(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) changePassword(w http.ResponseWriter, r *http.Request) {
	var payload changePasswordRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	if len(payload.NewPassword) < 8 || len(payload.NewPassword) > 72 {
		writeError(w, http.StatusBadRequest, "VALIDATION", "newPassword must contain 8 to 72 characters")
		return
	}
	principal := principalFromContext(r.Context())
	if principal == nil {
		writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Authentication required")
		return
	}
	if bcrypt.CompareHashAndPassword([]byte(principal.User.PasswordHash), []byte(payload.CurrentPassword)) != nil {
		writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Current password is incorrect")
		return
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(payload.NewPassword), 12)
	if err != nil {
		internalError(w, err)
		return
	}
	now := time.Now().UTC()
	err = s.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&store.User{}).Where("id = ?", principal.User.ID).Updates(map[string]any{
			"password_hash": string(hash), "updated_at": now,
		}).Error; err != nil {
			return err
		}
		// Changing a password invalidates every existing session (mobile bearer
		// and admin console) so a leaked token stops working immediately.
		if err := tx.Model(&store.AuthSession{}).
			Where("user_id = ? AND revoked_at IS NULL", principal.User.ID).
			Updates(map[string]any{"revoked_at": now}).Error; err != nil {
			return err
		}
		if err := tx.Model(&store.AdminSession{}).
			Where("user_id = ? AND revoked_at IS NULL", principal.User.ID).
			Updates(map[string]any{"revoked_at": now}).Error; err != nil {
			return err
		}
		return nil
	})
	if err != nil {
		internalError(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) authenticate(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		rawToken := bearerToken(r)
		if rawToken == "" {
			w.Header().Set("WWW-Authenticate", "Bearer")
			writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Invalid or missing bearer token")
			return
		}
		now := time.Now().UTC()
		var session store.AuthSession
		err := s.DB.Where(
			"token_hash = ? AND revoked_at IS NULL AND expires_at > ?",
			hashSessionToken(rawToken), now,
		).First(&session).Error
		if err != nil {
			w.Header().Set("WWW-Authenticate", "Bearer")
			writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Session is invalid or expired")
			return
		}
		var user store.User
		if err := s.DB.Where("id = ? AND status = ?", session.UserID, "active").First(&user).Error; err != nil {
			writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Account is unavailable")
			return
		}
		var member store.WorkspaceMember
		// A session is only valid while the user is still a member of its
		// workspace; removing the member revokes access without a token sweep.
		if err := s.DB.Where(
			"workspace_id = ? AND user_id = ?", session.WorkspaceID, user.ID,
		).First(&member).Error; err != nil {
			writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Workspace access is unavailable")
			return
		}
		var workspace store.Workspace
		if err := s.DB.Where("id = ?", session.WorkspaceID).First(&workspace).Error; err != nil {
			writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Workspace is unavailable")
			return
		}
		// All three headers are optional as a group for legacy clients only.
		// A mismatched binding cannot reach a receipt lookup, a pull or a mutation.
		instance, uid, wid := r.Header.Get("X-Qinghui-Instance"), r.Header.Get("X-Qinghui-User"), r.Header.Get("X-Qinghui-Workspace")
		if instance != "" || uid != "" || wid != "" {
			var identity store.SyncInstance
			if err := s.DB.First(&identity, "slot = 1").Error; err != nil {
				internalError(w, err)
				return
			}
			if instance != identity.InstanceID || uid != user.ID || wid != workspace.ID {
				writeError(w, http.StatusConflict, "SYNC_TARGET_CHANGED", "Sign in to the original sync destination")
				return
			}
		}
		if session.LastUsedAt == nil || now.Sub(*session.LastUsedAt) >= 5*time.Minute {
			// last_used_at is throttled; updating it on every request would make
			// reads write to the database.
			_ = s.DB.Model(&store.AuthSession{}).Where("id = ?", session.ID).
				Update("last_used_at", now).Error
			session.LastUsedAt = &now
		}
		principal := &requestPrincipal{
			User: user, Workspace: workspace, Membership: member, Session: session,
		}
		s.applyRequestPrincipal(r, user, workspace, session.ID)
		next.ServeHTTP(w, r.WithContext(context.WithValue(r.Context(), principalContextKey{}, principal)))
	})
}

func (s *Server) createSessionTx(
	tx *gorm.DB,
	user store.User,
	workspace store.Workspace,
	deviceID, deviceName string,
	now time.Time,
) (string, store.AuthSession, error) {
	raw, err := newSessionToken()
	if err != nil {
		return "", store.AuthSession{}, err
	}
	session := store.AuthSession{
		ID: newID("session"), UserID: user.ID, WorkspaceID: workspace.ID,
		TokenHash: hashSessionToken(raw), DeviceID: deviceID, DeviceName: deviceName,
		ExpiresAt:  now.Add(time.Duration(s.Config.SessionDays) * 24 * time.Hour),
		LastUsedAt: &now, CreatedAt: now,
	}
	if err := tx.Create(&session).Error; err != nil {
		return "", store.AuthSession{}, err
	}
	return raw, session, nil
}

func (s *Server) writeAuthResponse(w http.ResponseWriter, status int,
	user store.User,
	workspace store.Workspace,
	rawToken string,
	now time.Time,
) {
	var identity store.SyncInstance
	if err := s.DB.First(&identity, "slot = 1").Error; err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, status, map[string]any{
		"instanceId": identity.InstanceID,
		"token":      rawToken,
		"expiresAt":  now.Add(time.Duration(s.Config.SessionDays) * 24 * time.Hour).UTC().Format(time.RFC3339),
		"user": map[string]any{
			"id": user.ID, "email": user.Email, "displayName": user.DisplayName,
			"instanceRole": user.InstanceRole,
		},
		"workspace": map[string]any{
			"id": workspace.ID, "name": workspace.Name, "revision": workspace.Revision,
		},
	})
}

func (s *Server) loginAllowed(key string) bool {
	s.auth.mu.Lock()
	defer s.auth.mu.Unlock()
	window := s.auth.loginAttempts[key]
	cutoff := time.Now().Add(-5 * time.Minute)
	fresh := window.Times[:0]
	for _, attempt := range window.Times {
		if attempt.After(cutoff) {
			fresh = append(fresh, attempt)
		}
	}
	window.Times = fresh
	s.auth.loginAttempts[key] = window
	return len(fresh) < 8
}

func (s *Server) recordLoginFailure(key string) {
	s.auth.mu.Lock()
	defer s.auth.mu.Unlock()
	window := s.auth.loginAttempts[key]
	window.Times = append(window.Times, time.Now())
	s.auth.loginAttempts[key] = window
}

func (s *Server) clearLoginFailures(key string) {
	s.auth.mu.Lock()
	defer s.auth.mu.Unlock()
	delete(s.auth.loginAttempts, key)
}

func principalFromContext(ctx context.Context) *requestPrincipal {
	principal, _ := ctx.Value(principalContextKey{}).(*requestPrincipal)
	return principal
}

func bearerToken(r *http.Request) string {
	header := strings.TrimSpace(r.Header.Get("Authorization"))
	if !strings.HasPrefix(strings.ToLower(header), "bearer ") {
		return ""
	}
	return strings.TrimSpace(header[len("bearer "):])
}

func normalizeEmail(raw string) (string, error) {
	email := strings.ToLower(strings.TrimSpace(raw))
	address, err := mail.ParseAddress(email)
	if err != nil || address.Address != email || !strings.Contains(email, "@") {
		return "", errors.New("invalid email address")
	}
	return email, nil
}

func newSessionToken() (string, error) {
	bytes := make([]byte, 32)
	if _, err := rand.Read(bytes); err != nil {
		return "", err
	}
	return base64.RawURLEncoding.EncodeToString(bytes), nil
}

func hashSessionToken(token string) string {
	sum := sha256.Sum256([]byte(token))
	return hex.EncodeToString(sum[:])
}

func remoteIP(r *http.Request) string {
	host := r.RemoteAddr
	if index := strings.LastIndex(host, ":"); index >= 0 {
		host = host[:index]
	}
	return host
}

var (
	errRegistrationClosed = errors.New("registration is closed")
	errEmailExists        = errors.New("email already exists")
)
