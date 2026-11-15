package config

import (
	"errors"
	"os"
	"strconv"
	"strings"
	"time"
)

type Config struct {
	DatabaseURL        string
	APIToken           string
	WorkspaceID        string
	Timezone           *time.Location
	TimezoneName       string
	SecretMaterial     string
	ExternalSyncEvery  time.Duration
	ExternalSyncOnBoot bool
}

func Load() (Config, error) {
	token := strings.TrimSpace(os.Getenv("QINGHUI_API_TOKEN"))
	if token == "" {
		return Config{}, errors.New("QINGHUI_API_TOKEN must be set")
	}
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
		secret = token
	}
	return Config{
		DatabaseURL:        envOr("QINGHUI_DATABASE_URL", "sqlite:///./data/qinghui.db"),
		APIToken:           token,
		WorkspaceID:        envOr("QINGHUI_WORKSPACE_ID", "ws_default"),
		Timezone:           tz,
		TimezoneName:       tzName,
		SecretMaterial:     secret,
		ExternalSyncEvery:  time.Duration(seconds) * time.Second,
		ExternalSyncOnBoot: envBool("QINGHUI_EXTERNAL_SYNC_ON_BOOT", true),
	}, nil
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
