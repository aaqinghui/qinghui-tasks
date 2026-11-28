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

type PendingDeviceLogin struct {
	BaseURL    string `json:"baseUrl"`
	DeviceCode string `json:"deviceCode"`
	DeviceID   string `json:"deviceId,omitempty"`
	ExpiresAt  string `json:"expiresAt"`
	Interval   int    `json:"interval"`
}

type File struct {
	Version            int                 `json:"version,omitempty"`
	BaseURL            string              `json:"baseUrl,omitempty"`
	Token              string              `json:"token,omitempty"`
	LastEmail          string              `json:"lastEmail,omitempty"`
	Timezone           string              `json:"timezone,omitempty"`
	DeviceID           string              `json:"deviceId,omitempty"`
	PendingDeviceLogin *PendingDeviceLogin `json:"pendingDeviceLogin,omitempty"`
}

func DefaultPath() string {
	if value := strings.TrimSpace(os.Getenv("QINGHUI_CONFIG")); value != "" {
		return value
	}
	return filepath.Join(homeDir(), ".config", "qinghui", "config.json")
}

func LegacyPath() string {
	return filepath.Join(homeDir(), ".qinghui", "config.json")
}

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

func Origin(value string) string {
	normalized, err := NormalizeBaseURL(value)
	if err != nil {
		return ""
	}
	parts := strings.SplitN(normalized, "://", 2)
	return parts[0] + "://" + strings.SplitN(parts[1], "/", 2)[0]
}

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
