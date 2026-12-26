package cli

import (
	"bufio"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/url"
	"os"
	"strings"
	"time"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/api"
	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/config"
	"golang.org/x/term"
)

type Options struct {
	BaseURL  string
	Server   string
	Token    string
	DeviceID string
	Timezone string
	Config   string
	EnvFile  string
	JSON     bool
	Output   string
	Timeout  string
	Verbose  bool
}

// App holds process-wide IO and resolved options. Commands must use its writers
// rather than os.Stdout/os.Stderr so tests and callers can capture output.
type App struct {
	Version string
	In      io.Reader
	Out     io.Writer
	Err     io.Writer
	Options Options

	env      map[string]string
	file     config.File
	filePath string
	loaded   bool
}

// New returns an App bound to the real stdin/stdout/stderr.
func New(version string) *App {
	return &App{
		Version: version,
		In:      os.Stdin,
		Out:     os.Stdout,
		Err:     os.Stderr,
	}
}

// Load resolves the env-file and config path once. Precedence is --config,
// QINGHUI_CONFIG, then the default path; when the default file has no server,
// the legacy location is used so pre-0.3 installs keep working.
func (a *App) Load() error {
	if a.loaded {
		return nil
	}
	envPath := strings.TrimSpace(a.Options.EnvFile)
	if envPath == "" {
		envPath = firstNonEmpty(os.Getenv("QINGHUI_ENV_FILE"), "")
	}
	if envPath != "" {
		values, err := config.ParseEnvFile(envPath)
		if err != nil {
			return NewError("CONFIG_ERROR", 1, fmt.Errorf("无法读取环境文件 %s: %w", envPath, err))
		}
		a.env = values
	} else {
		a.env = map[string]string{}
	}
	path := strings.TrimSpace(a.Options.Config)
	if path == "" {
		path = a.envValue("QINGHUI_CONFIG")
	}
	if path == "" {
		path = config.DefaultPath()
	}
	file, err := config.Load(path)
	if err != nil {
		return NewError("CONFIG_ERROR", 1, err)
	}
	if file.BaseURL == "" && path == config.DefaultPath() {
		if legacy, legacyErr := config.Load(config.LegacyPath()); legacyErr == nil && legacy.BaseURL != "" {
			file = legacy
			path = config.LegacyPath()
		}
	}
	a.file = file
	a.filePath = path
	a.loaded = true
	return nil
}

// BaseURL resolves the server address from --server/--base-url, the environment
// and the saved config, in that order. It normalizes the value and reports a
// usage error when required and absent.
func (a *App) BaseURL(required bool) (string, error) {
	value := firstNonEmpty(a.Options.Server, a.Options.BaseURL, os.Getenv("QINGHUI_API_URL"),
		a.envValue("QINGHUI_API_URL"), a.file.BaseURL)
	if value == "" {
		if required {
			return "", NewUsageError("缺少服务器地址。传入 --server，或先完成 auth login。")
		}
		return "", nil
	}
	normalized, err := config.NormalizeBaseURL(value)
	if err != nil {
		return "", NewUsageError(err.Error())
	}
	return normalized, nil
}

// Timezone returns the IANA zone used for natural-language dates and lunar
// calculations, falling back to Asia/Shanghai.
func (a *App) Timezone() string {
	value := firstNonEmpty(a.Options.Timezone, os.Getenv("QINGHUI_TIMEZONE"),
		a.envValue("QINGHUI_TIMEZONE"), a.file.Timezone)
	if value == "" {
		value = config.DefaultTimezone
	}
	return value
}

// DeviceID identifies this CLI installation in audit and sync metadata.
func (a *App) DeviceID() string {
	value := firstNonEmpty(a.Options.DeviceID, os.Getenv("QINGHUI_DEVICE_ID"),
		a.envValue("QINGHUI_DEVICE_ID"), a.file.DeviceID)
	if value == "" {
		value = config.DefaultDeviceID
	}
	return value
}

// Timeout parses --timeout/QINGHUI_TIMEOUT; non-positive or malformed values are
// usage errors rather than silently falling back.
func (a *App) Timeout() (time.Duration, error) {
	raw := firstNonEmpty(a.Options.Timeout, os.Getenv("QINGHUI_TIMEOUT"), a.envValue("QINGHUI_TIMEOUT"))
	if raw == "" {
		return 20 * time.Second, nil
	}
	value, err := time.ParseDuration(raw)
	if err != nil || value <= 0 {
		return 0, NewUsageError("QINGHUI_TIMEOUT 必须是正数时长，例如 20s")
	}
	return value, nil
}

// JSONOutput reports whether machine-readable output was requested via --json or
// output=json.
func (a *App) JSONOutput() bool {
	value := firstNonEmpty(a.Options.Output, os.Getenv("QINGHUI_OUTPUT"), a.envValue("QINGHUI_OUTPUT"))
	return a.Options.JSON || strings.EqualFold(value, "json")
}

// Token resolves the bearer token from --token, the environment, then the saved
// login.
func (a *App) Token() string {
	return firstNonEmpty(a.Options.Token, os.Getenv("QINGHUI_SESSION_TOKEN"),
		a.envValue("QINGHUI_SESSION_TOKEN"), a.file.Token)
}

// Client builds an authenticated client and validates the timezone up front.
func (a *App) Client(command string) (*api.Client, error) {
	base, err := a.BaseURL(true)
	if err != nil {
		return nil, err
	}
	timezone := a.Timezone()
	if _, err := time.LoadLocation(timezone); err != nil {
		return nil, NewUsageError("无效时区：" + timezone)
	}
	timeout, err := a.Timeout()
	if err != nil {
		return nil, err
	}
	token := a.Token()
	// Never send a saved token to a different origin: --server may point at an
	// attacker or a test instance, and the token must not leak across servers.
	if a.file.Token != "" && token == a.file.Token &&
		a.file.BaseURL != "" && !config.SameOrigin(base, a.file.BaseURL) {
		return nil, NewError("TOKEN_ORIGIN_MISMATCH", 1, fmt.Errorf(
			"已保存的会话属于 %s，不能发送到 %s；请重新登录或显式提供 token",
			config.Origin(a.file.BaseURL), config.Origin(base)))
	}
	client := api.NewClient(base, token, a.DeviceID(), a.Version, timeout)
	return client.WithCommand(command), nil
}

// PublicClient builds a client without a token for login and health checks.
func (a *App) PublicClient(command string) (*api.Client, error) {
	base, err := a.BaseURL(true)
	if err != nil {
		return nil, err
	}
	timeout, err := a.Timeout()
	if err != nil {
		return nil, err
	}
	return api.NewClient(base, "", a.DeviceID(), a.Version, timeout).WithCommand(command), nil
}

// Save mutates the in-memory config and writes it atomically. The mutate callback
// lets callers update one field without rebuilding the whole file.
func (a *App) Save(mutate func(*config.File)) error {
	mutate(&a.file)
	if err := config.Save(a.filePath, a.file); err != nil {
		return NewError("CONFIG_WRITE", 1, fmt.Errorf("无法写入配置 %s: %w", a.filePath, err))
	}
	return nil
}

func (a *App) ConfigFilePath() string {
	return a.filePath
}

func (a *App) PendingLogin() *config.PendingDeviceLogin {
	return a.file.PendingDeviceLogin
}

func (a *App) Print(value any) {
	if a.JSONOutput() {
		a.PrintJSON(value)
		return
	}
	raw, _ := json.MarshalIndent(value, "", "  ")
	fmt.Fprintln(a.Out, string(raw))
}

// PrintJSON writes indented JSON with HTML escaping disabled, so titles and notes
// containing <, > or & stay readable for agents.
func (a *App) PrintJSON(value any) {
	encoder := json.NewEncoder(a.Out)
	encoder.SetIndent("", "  ")
	encoder.SetEscapeHTML(false)
	_ = encoder.Encode(value)
}

func (a *App) Warn(message string) {
	fmt.Fprintln(a.Err, "提示："+message)
}

func (a *App) ReadLine(prompt string) (string, error) {
	fmt.Fprint(a.Out, prompt)
	reader := bufio.NewReader(a.In)
	value, err := reader.ReadString('\n')
	if err != nil && !errors.Is(err, io.EOF) {
		return "", err
	}
	return strings.TrimSpace(value), nil
}

// ReadSecret reads a password without echo when stdin is a terminal. In
// non-interactive use the caller must opt into --password-stdin.
func (a *App) ReadSecret(prompt string, fromStdin bool) (string, error) {
	if fromStdin {
		reader := bufio.NewReader(a.In)
		value, err := reader.ReadString('\n')
		if err != nil && !errors.Is(err, io.EOF) {
			return "", err
		}
		return strings.TrimSpace(value), nil
	}
	if file, ok := a.In.(*os.File); ok && term.IsTerminal(int(file.Fd())) {
		fmt.Fprint(a.Out, prompt)
		raw, err := term.ReadPassword(int(file.Fd()))
		fmt.Fprintln(a.Out)
		if err != nil {
			return "", err
		}
		return strings.TrimSpace(string(raw)), nil
	}
	return "", NewUsageError("非交互环境请使用 --password-stdin，或通过设备登录授权。")
}

func (a *App) envValue(key string) string {
	if value := strings.TrimSpace(os.Getenv(key)); value != "" {
		return value
	}
	return strings.TrimSpace(a.env[key])
}

func (a *App) ClientForToken(baseURL, token, command string) (*api.Client, error) {
	timeout, err := a.Timeout()
	if err != nil {
		return nil, err
	}
	return api.NewClient(baseURL, token, a.DeviceID(), a.Version, timeout).WithCommand(command), nil
}

func firstNonEmpty(values ...string) string {
	for _, value := range values {
		if strings.TrimSpace(value) != "" {
			return strings.TrimSpace(value)
		}
	}
	return ""
}

// Query builds query values, skipping blank strings so optional filters stay off
// the wire.
func Query(values map[string]string) url.Values {
	result := url.Values{}
	for key, value := range values {
		if strings.TrimSpace(value) != "" {
			result.Set(key, value)
		}
	}
	return result
}
