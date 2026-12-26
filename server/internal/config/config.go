// Package config loads server settings from environment variables (and the
// .env file loaded by the entrypoint). Numeric settings are bounded and unknown
// or malformed values fall back to defaults, so a typo cannot disable session
// expiry or audit retention.
package config

import (
	"errors"
	"os"
	"strconv"
	"strings"
	"time"
)

// Config is the immutable server configuration resolved once at startup.
// SecretMaterial keys credential encryption and device-code hashing; changing it
// makes previously stored encrypted values unreadable.
type Config struct {
	DatabaseURL        string
	WorkspaceID        string
	Timezone           *time.Location
	TimezoneName       string
	SecretMaterial     string
	AllowRegistration  bool
	SessionDays        int
	AdminSessionHours  int
	AuditRetentionDays int
	PublicURL          string
	ExternalSyncEvery  time.Duration
	ExternalSyncOnBoot bool
}

// Load reads the configuration once at startup. QINGHUI_SECRET_KEY is required;
// every other setting has a documented default.
func Load() (Config, error) {
	tzName := envOr("QINGHUI_TIMEZONE", "Asia/Shanghai")
	tz, err := time.LoadLocation(tzName)
	if err != nil {
		return Config{}, err
	}
	seconds := 900
	if raw := strings.TrimSpace(os.Getenv("QINGHUI_EXTERNAL_SYNC_SECONDS")); raw != "" {
		if parsed, parseErr := strconv.Atoi(raw); parseErr == nil && parsed >= 60 {
			seconds = parsed
		}
	}
	secret := strings.TrimSpace(os.Getenv("QINGHUI_SECRET_KEY"))
	if secret == "" {
		return Config{}, errors.New("QINGHUI_SECRET_KEY must be set")
	}
	sessionDays := envInt("QINGHUI_SESSION_DAYS", 30, 1, 365)
	adminSessionHours := envInt("QINGHUI_ADMIN_SESSION_HOURS", 12, 1, 168)
	auditRetentionDays := envInt("QINGHUI_AUDIT_RETENTION_DAYS", 30, 1, 3650)
	return Config{
		DatabaseURL:        envOr("QINGHUI_DATABASE_URL", "sqlite:///./data/qinghui.db"),
		WorkspaceID:        envOr("QINGHUI_WORKSPACE_ID", "ws_default"),
		Timezone:           tz,
		TimezoneName:       tzName,
		SecretMaterial:     secret,
		AllowRegistration:  envBool("QINGHUI_ALLOW_REGISTRATION", false),
		SessionDays:        sessionDays,
		AdminSessionHours:  adminSessionHours,
		AuditRetentionDays: auditRetentionDays,
		PublicURL:          strings.TrimRight(envOr("QINGHUI_PUBLIC_URL", ""), "/"),
		ExternalSyncEvery:  time.Duration(seconds) * time.Second,
		ExternalSyncOnBoot: envBool("QINGHUI_EXTERNAL_SYNC_ON_BOOT", true),
	}, nil
}

func envInt(key string, fallback, minimum, maximum int) int {
	raw := strings.TrimSpace(os.Getenv(key))
	if raw == "" {
		return fallback
	}
	// Out-of-range values are treated as absent rather than clamped, so a
	// misconfiguration is visible by its default instead of a surprising value.
	value, err := strconv.Atoi(raw)
	if err != nil || value < minimum || value > maximum {
		return fallback
	}
	return value
}

func envOr(key, fallback string) string {
	if value := strings.TrimSpace(os.Getenv(key)); value != "" {
		return value
	}
	return fallback
}

func envBool(key string, fallback bool) bool {
	raw := strings.TrimSpace(os.Getenv(key))
	if raw == "" {
		return fallback
	}
	value, err := strconv.ParseBool(raw)
	if err != nil {
		return fallback
	}
	return value
}
