// Package config stores the CLI's per-user configuration: server URL, session
// token, timezone, device ID and an in-progress device login. Writes are atomic
// and restricted to the user; the file is the only credential store, so its
// shape must stay backward compatible across CLI versions.
package config

import (
	"bufio"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
)

const (
	DefaultTimezone = "Asia/Shanghai"
	DefaultDeviceID = "qinghui-cli"
)

// PendingDeviceLogin lets `auth login begin` and `auth login finish` run in
// separate processes while the user approves the code in a browser.
type PendingDeviceLogin struct {
	BaseURL    string `json:"baseUrl"`
	DeviceCode string `json:"deviceCode"`
	DeviceID   string `json:"deviceId,omitempty"`
	ExpiresAt  string `json:"expiresAt"`
	Interval   int    `json:"interval"`
}

// File is the on-disk config. Version allows future migrations; unknown fields
// written by a newer CLI are ignored by older binaries, not rejected.
type File struct {
	Version            int                 `json:"version,omitempty"`
	BaseURL            string              `json:"baseUrl,omitempty"`
	Token              string              `json:"token,omitempty"`
	LastEmail          string              `json:"lastEmail,omitempty"`
	Timezone           string              `json:"timezone,omitempty"`
	DeviceID           string              `json:"deviceId,omitempty"`
	PendingDeviceLogin *PendingDeviceLogin `json:"pendingDeviceLogin,omitempty"`
}

// DefaultPath returns QINGHUI_CONFIG or the per-user config location.
func DefaultPath() string {
	if value := strings.TrimSpace(os.Getenv("QINGHUI_CONFIG")); value != "" {
		return value
	}
	return filepath.Join(homeDir(), ".config", "qinghui", "config.json")
}

// LegacyPath is the older config location; it is read only as a fallback when
// the default path has no server URL yet.
func LegacyPath() string {
	return filepath.Join(homeDir(), ".qinghui", "config.json")
}

// Load reads the config file. A missing file is not an error: the CLI can run
// from flags or environment alone.
func Load(path string) (File, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return File{}, nil
		}
		return File{}, err
	}
	var file File
	if err := json.Unmarshal(raw, &file); err != nil {
		return File{}, fmt.Errorf("parse config %s: %w", path, err)
	}
	return file, nil
}

// Save writes through a synced temp file and renames it into place, so a crash
// cannot leave a truncated config. The directory is 0700 and the file 0600
// because it contains a session token.
func Save(path string, file File) error {
	file.Version = 1
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return err
	}
	raw, err := json.MarshalIndent(file, "", "  ")
	if err != nil {
		return err
	}
	raw = append(raw, '\n')
	temp, err := os.CreateTemp(filepath.Dir(path), ".config-*.tmp")
	if err != nil {
		return err
	}
	tempName := temp.Name()
	defer os.Remove(tempName)
	if err := temp.Chmod(0o600); err != nil {
		_ = temp.Close()
		return err
	}
	if _, err := temp.Write(raw); err != nil {
		_ = temp.Close()
		return err
	}
	if err := temp.Sync(); err != nil {
		_ = temp.Close()
		return err
	}
	if err := temp.Close(); err != nil {
		return err
	}
	return os.Rename(tempName, path)
}

// ParseEnvFile reads KEY=VALUE lines, ignoring comments, a leading "export " and
// matching single or double quotes. Malformed lines are skipped, not fatal.
func ParseEnvFile(path string) (map[string]string, error) {
	values := map[string]string{}
	file, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer file.Close()
	scanner := bufio.NewScanner(file)
	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		line = strings.TrimPrefix(line, "export ")
		key, value, ok := strings.Cut(line, "=")
		if !ok {
			continue
		}
		key = strings.TrimSpace(key)
		value = strings.TrimSpace(value)
		if len(value) >= 2 {
			if (value[0] == '"' && value[len(value)-1] == '"') ||
				(value[0] == '\'' && value[len(value)-1] == '\'') {
				value = value[1 : len(value)-1]
			}
		}
		if key != "" {
			values[key] = value
		}
	}
	return values, scanner.Err()
}

// NormalizeBaseURL trims slashes and defaults the scheme to https. It rejects
// query strings, fragments and embedded credentials because the value is used as
// a request base and in token-origin checks.
func NormalizeBaseURL(raw string) (string, error) {
	value := strings.TrimSpace(raw)
	if value == "" {
		return "", errors.New("服务器地址不能为空")
	}
	if !strings.Contains(value, "://") {
		value = "https://" + value
	}
	value = strings.TrimRight(value, "/")
	parts := strings.SplitN(value, "://", 2)
	if len(parts) != 2 || (parts[0] != "http" && parts[0] != "https") {
		return "", errors.New("服务器地址必须使用 http 或 https")
	}
	if strings.ContainsAny(parts[1], "?#") {
		return "", errors.New("服务器地址不能包含查询参数或片段")
	}
	if strings.Contains(parts[1], "@") {
		return "", errors.New("服务器地址不能包含用户名或密码")
	}
	if strings.TrimSpace(parts[1]) == "" {
		return "", errors.New("服务器地址缺少主机名")
	}
	return value, nil
}

// SameOrigin compares scheme, host and port (path prefixes are ignored) so a
// saved token is not sent to a different server reached through --server.
func SameOrigin(left, right string) bool {
	parse := func(value string) string {
		normalized, err := NormalizeBaseURL(value)
		if err != nil {
			return ""
		}
		parts := strings.SplitN(normalized, "://", 2)
		host := strings.SplitN(parts[1], "/", 2)[0]
		return strings.ToLower(parts[0] + "://" + host)
	}
	return parse(left) != "" && parse(left) == parse(right)
}

// Origin returns the scheme and host of a normalized URL, used in user-facing
// token-origin mismatch messages.
func Origin(value string) string {
	normalized, err := NormalizeBaseURL(value)
	if err != nil {
		return ""
	}
	parts := strings.SplitN(normalized, "://", 2)
	return parts[0] + "://" + strings.SplitN(parts[1], "/", 2)[0]
}

// MaskToken keeps only the first and last four characters for display; short
// tokens are hidden entirely.
func MaskToken(value string) string {
	if value == "" {
		return ""
	}
	if len(value) <= 8 {
		return "********"
	}
	return value[:4] + "…" + value[len(value)-4:]
}

func homeDir() string {
	home, err := os.UserHomeDir()
	if err != nil {
		return "."
	}
	return home
}
