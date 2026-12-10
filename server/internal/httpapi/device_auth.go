package httpapi

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/qinghui/tasks-server/internal/store"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)

const deviceAuthTTL = 10 * time.Minute

type deviceStartRequest struct {
	ClientKind string `json:"clientKind"`
	DeviceID   string `json:"deviceId"`
	DeviceName string `json:"deviceName"`
}

type deviceApproveRequest struct {
	UserCode string `json:"userCode"`
	Email    string `json:"email"`
	Password string `json:"password"`
}

type deviceTokenRequest struct {
	DeviceCode string `json:"deviceCode"`
}

func (s *Server) deviceAuthStart(w http.ResponseWriter, r *http.Request) {
	var payload deviceStartRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	kind := normalizedClientKind(payload.ClientKind)
	if kind == "" {
		kind = "cli"
	}
	deviceID := boundedHeader(payload.DeviceID, 128)
	if deviceID == "" {
		deviceID = boundedHeader(r.Header.Get("X-Device-Id"), 128)
	}
	deviceName := boundedHeader(payload.DeviceName, 120)
	if deviceName == "" {
		deviceName = "qinghui-cli"
	}
	deviceCode, err := newSessionToken()
	if err != nil {
		internalError(w, err)
		return
	}
	userCode, err := newDeviceUserCode()
	if err != nil {
		internalError(w, err)
		return
	}
	now := time.Now().UTC()
	request := store.DeviceAuthRequest{
		ID: newID("dvauth"), DeviceCodeHash: s.hashDeviceSecret(deviceCode),
		// Only hashes are persisted: the one-time codes are shown once to the
		// caller and cannot be recovered from the database.
		UserCodeHash: s.hashDeviceSecret(normalizeUserCode(userCode)),
		ClientKind:   kind, DeviceID: deviceID, DeviceName: deviceName,
		CreatedAt: now, ExpiresAt: now.Add(deviceAuthTTL), PollIntervalSeconds: 2,
	}
	if err := s.DB.Create(&request).Error; err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"deviceCode":      deviceCode,
		"userCode":        userCode,
		"verificationUri": s.deviceVerificationURI(r, userCode),
		"expiresAt":       request.ExpiresAt.UTC().Format(time.RFC3339),
		"interval":        request.PollIntervalSeconds,
	})
}

func (s *Server) deviceAuthApprove(w http.ResponseWriter, r *http.Request) {
	var payload deviceApproveRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	userCode := normalizeUserCode(payload.UserCode)
	if len(userCode) != 8 {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid user code")
		return
	}
	email, err := normalizeEmail(payload.Email)
	if err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", err.Error())
		return
	}
	attemptKey := "device|" + email + "|" + remoteIP(r)
	if !s.loginAllowed(attemptKey) {
		writeError(w, http.StatusTooManyRequests, "RATE_LIMITED", "Too many login attempts; try again later")
		return
	}
	var request store.DeviceAuthRequest
	now := time.Now().UTC()
	if err := s.DB.Where(
		"user_code_hash = ? AND expires_at > ? AND consumed_at IS NULL",
		s.hashDeviceSecret(userCode), now,
	).Order("created_at DESC").First(&request).Error; err != nil {
		s.recordLoginFailure(attemptKey)
		if errors.Is(err, gorm.ErrRecordNotFound) {
			writeError(w, http.StatusNotFound, "DEVICE_CODE_NOT_FOUND", "Login request was not found or has expired")
		} else {
			internalError(w, err)
		}
		return
	}
	if request.ApprovedAt != nil {
		writeError(w, http.StatusConflict, "DEVICE_CODE_APPROVED", "Login request was already approved")
		return
	}
	var user store.User
	if err := s.DB.Where("LOWER(email) = ?", email).First(&user).Error; err != nil {
		s.recordLoginFailure(attemptKey)
		writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Invalid email or password")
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
	result := s.DB.Model(&store.DeviceAuthRequest{}).
		Where("id = ? AND approved_at IS NULL AND consumed_at IS NULL AND expires_at > ?", request.ID, now).
		Updates(map[string]any{"approved_at": now, "approved_user_id": user.ID})
	if result.Error != nil {
		internalError(w, result.Error)
		return
	}
	// RowsAffected is the compare-and-swap: a concurrent approve/poll must not
	// approve the same request twice.
	if result.RowsAffected != 1 {
		writeError(w, http.StatusConflict, "DEVICE_CODE_APPROVED", "Login request is no longer available")
		return
	}
	s.clearLoginFailures(attemptKey)
	s.applyRequestPrincipal(r, user, store.Workspace{ID: member.WorkspaceID}, "")
	writeJSON(w, http.StatusOK, map[string]any{
		"approved": true,
		"user": map[string]any{
			"id": user.ID, "email": user.Email, "displayName": user.DisplayName,
		},
		"expiresAt": request.ExpiresAt.UTC().Format(time.RFC3339),
	})
}

func (s *Server) deviceAuthToken(w http.ResponseWriter, r *http.Request) {
	var payload deviceTokenRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	rawCode := strings.TrimSpace(payload.DeviceCode)
	if rawCode == "" {
		writeError(w, http.StatusBadRequest, "VALIDATION", "deviceCode is required")
		return
	}
	var request store.DeviceAuthRequest
	if err := s.DB.Where("device_code_hash = ?", s.hashDeviceSecret(rawCode)).
		First(&request).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			writeError(w, http.StatusNotFound, "DEVICE_CODE_NOT_FOUND", "Login request was not found")
		} else {
			internalError(w, err)
		}
		return
	}
	now := time.Now().UTC()
	if request.ConsumedAt != nil {
		writeError(w, http.StatusConflict, "DEVICE_CODE_CONSUMED", "Login request was already consumed")
		return
	}
	if !now.Before(request.ExpiresAt) {
		writeError(w, http.StatusGone, "DEVICE_CODE_EXPIRED", "Login request has expired")
		return
	}
	if request.ApprovedAt == nil || request.ApprovedUserID == nil {
		// Pending is a normal outcome, not an error; 202 tells the CLI to poll
		// again after the advertised interval.
		_ = s.DB.Model(&store.DeviceAuthRequest{}).Where("id = ?", request.ID).
			Update("last_polled_at", now).Error
		writeJSON(w, http.StatusAccepted, map[string]any{
			"status": "pending", "interval": request.PollIntervalSeconds,
			"expiresAt": request.ExpiresAt.UTC().Format(time.RFC3339),
		})
		return
	}
	var user store.User
	if err := s.DB.Where("id = ? AND status = ?", *request.ApprovedUserID, "active").
		First(&user).Error; err != nil {
		writeError(w, http.StatusUnauthorized, "UNAUTHORIZED", "Account is unavailable")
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
	var rawToken string
	var session store.AuthSession
	err := s.DB.Transaction(func(tx *gorm.DB) error {
		// Consume the request in the same transaction that creates the session;
		// a poll that loses the CAS race must not receive a second token.
		result := tx.Model(&store.DeviceAuthRequest{}).
			Where("id = ? AND consumed_at IS NULL AND approved_at IS NOT NULL AND expires_at > ?", request.ID, now).
			Update("consumed_at", now)
		if result.Error != nil {
			return result.Error
		}
		if result.RowsAffected != 1 {
			return errDeviceCodeConsumed
		}
		user.LastLoginAt = &now
		user.UpdatedAt = now
		if err := tx.Save(&user).Error; err != nil {
			return err
		}
		var createErr error
		rawToken, session, createErr = s.createSessionTx(
			tx, user, workspace, request.DeviceID, request.DeviceName, now,
		)
		return createErr
	})
	if err != nil {
		if errors.Is(err, errDeviceCodeConsumed) {
			writeError(w, http.StatusConflict, "DEVICE_CODE_CONSUMED", "Login request was already consumed")
		} else {
			internalError(w, err)
		}
		return
	}
	s.applyRequestPrincipal(r, user, workspace, session.ID)
	writeJSON(w, http.StatusOK, s.authResponse(user, workspace, rawToken, now))
}

var errDeviceCodeConsumed = errors.New("device code already consumed")

func (s *Server) hashDeviceSecret(value string) string {
	mac := hmac.New(sha256.New, []byte(s.Config.SecretMaterial))
	mac.Write([]byte(value))
	return hex.EncodeToString(mac.Sum(nil))
}

func (s *Server) deviceVerificationURI(r *http.Request, userCode string) string {
	base := strings.TrimRight(s.Config.PublicURL, "/")
	if base == "" {
		scheme := "http"
		if isSecureRequest(r) {
			scheme = "https"
		}
		host := strings.TrimSpace(r.Host)
		if host == "" {
			host = "127.0.0.1:8080"
		}
		base = scheme + "://" + host
	}
	return base + "/device?code=" + url.QueryEscape(userCode)
}

func newDeviceUserCode() (string, error) {
	// The alphabet omits easily confused characters (0/O and 1/I) because users
	// type this code into the browser by hand.
	const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	raw := make([]byte, 8)
	if _, err := rand.Read(raw); err != nil {
		return "", err
	}
	chars := make([]byte, 8)
	for index, value := range raw {
		chars[index] = alphabet[int(value)%len(alphabet)]
	}
	return string(chars[:4]) + "-" + string(chars[4:]), nil
}

func normalizeUserCode(value string) string {
	// Users may type spaces, dashes or lowercase; the lookup uses the normalized
	// form, so formatting never causes a "code not found".
	value = strings.ToUpper(strings.TrimSpace(value))
	var builder strings.Builder
	for _, char := range value {
		if (char >= 'A' && char <= 'Z') || (char >= '0' && char <= '9') {
			builder.WriteRune(char)
		}
	}
	return builder.String()
}
