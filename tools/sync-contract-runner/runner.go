package synccontract

import (
	"bytes"
	"context"
	"crypto/rand"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/qinghui/tasks-server/internal/config"
	"github.com/qinghui/tasks-server/internal/external"
	"github.com/qinghui/tasks-server/internal/httpapi"
	"github.com/qinghui/tasks-server/internal/secure"
	"github.com/qinghui/tasks-server/internal/store"
)

type Environment struct {
	Server   string `json:"server"`
	Database string `json:"database"`
	Port     string `json:"port"`
	Accounts string `json:"accounts"`
	Cleanup  string `json:"cleanup,omitempty"`
}

type Cleanup struct {
	ServerClosed         bool `json:"serverClosed"`
	DatabaseClosed       bool `json:"databaseClosed"`
	TempDatabaseRemoved  bool `json:"tempDatabaseRemoved"`
	TempDirectoryRemoved bool `json:"tempDirectoryRemoved"`
}

type Summary struct {
	Scenarios       int    `json:"scenarios"`
	ScenariosPassed int    `json:"scenariosPassed"`
	ScenariosFailed int    `json:"scenariosFailed"`
	Steps           int    `json:"steps"`
	StepsPassed     int    `json:"stepsPassed"`
	StepsFailed     int    `json:"stepsFailed"`
	Result          string `json:"result"`
}

type Report struct {
	SchemaVersion       int              `json:"schemaVersion"`
	Contract            string           `json:"contract"`
	ContractVersion     int              `json:"contractVersion"`
	APIVersion          string           `json:"apiVersion"`
	Runner              string           `json:"runner"`
	Environment         Environment      `json:"environment"`
	Cleanup             Cleanup          `json:"cleanup"`
	Summary             Summary          `json:"summary"`
	Scenarios           []ScenarioResult `json:"scenarios"`
	KnownDeviations     []KnownDeviation `json:"knownDeviations,omitempty"`
	ImplementationNotes []string         `json:"implementationNotes,omitempty"`
	SetupError          string           `json:"setupError,omitempty"`
}

type ScenarioResult struct {
	ID                  string       `json:"id"`
	Title               string       `json:"title"`
	Status              string       `json:"status"`
	ClientSemantics     []string     `json:"clientSemantics,omitempty"`
	StoppedAfterFailure bool         `json:"stoppedAfterFailure,omitempty"`
	Steps               []StepResult `json:"steps"`
}

type StepResult struct {
	ID          string        `json:"id"`
	Description string        `json:"description"`
	Method      string        `json:"method"`
	Path        string        `json:"path"`
	Status      string        `json:"status"`
	HTTPStatus  int           `json:"httpStatus,omitempty"`
	Checks      []CheckResult `json:"checks,omitempty"`
	Captured    []string      `json:"captured,omitempty"`
	Request     any           `json:"request,omitempty"`
	Response    any           `json:"response,omitempty"`
	Error       string        `json:"error,omitempty"`
}

type Runner struct {
	baseURL string
	client  *http.Client
	vars    *Variables
}

func NewRunner(baseURL string, vars *Variables) *Runner {
	return &Runner{
		baseURL: baseURL,
		client:  &http.Client{Timeout: 30 * time.Second},
		vars:    vars,
	}
}

func (r *Runner) Run(contract *Contract) []ScenarioResult {
	results := make([]ScenarioResult, 0, len(contract.Scenarios))
	for _, scenario := range contract.Scenarios {
		result := ScenarioResult{
			ID: scenario.ID, Title: scenario.Title, Status: "passed",
			ClientSemantics: scenario.ClientSemantics,
		}
		for _, step := range scenario.Steps {
			stepResult := r.execute(step)
			result.Steps = append(result.Steps, stepResult)
			if stepResult.Status != "passed" {
				result.Status = "failed"
				result.StoppedAfterFailure = true
				break
			}
		}
		results = append(results, result)
	}
	return results
}

func (r *Runner) execute(step Step) StepResult {
	result := StepResult{
		ID: step.ID, Description: step.Description, Method: step.Method,
		Path: step.Path, Status: "passed",
	}
	resolvedPath, err := resolveString(step.Path, r.vars)
	if err != nil {
		return failedStep(result, err, r.baseURL)
	}
	result.Path = resolvedPath

	resolvedBody, err := resolveValue(step.Body, r.vars)
	if err != nil {
		return failedStep(result, err, r.baseURL)
	}
	result.Request = sanitize(resolvedBody)

	var payload []byte
	if step.Body != nil {
		payload, err = json.Marshal(resolvedBody)
		if err != nil {
			return failedStep(result, err, r.baseURL)
		}
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	request, err := http.NewRequestWithContext(ctx, step.Method, r.baseURL+resolvedPath, bytes.NewReader(payload))
	if err != nil {
		return failedStep(result, err, r.baseURL)
	}
	for name, rawValue := range step.Headers {
		value, err := resolveString(rawValue, r.vars)
		if err != nil {
			return failedStep(result, err, r.baseURL)
		}
		request.Header.Set(name, value)
	}
	if step.Body != nil {
		request.Header.Set("Content-Type", "application/json")
	}
	request.Header.Set("Accept", "application/json")
	if step.Auth != "" {
		token, err := r.resolveAuth(step.Auth)
		if err != nil {
			return failedStep(result, err, r.baseURL)
		}
		request.Header.Set("Authorization", "Bearer "+token)
	}

	response, err := r.client.Do(request)
	if err != nil {
		return failedStep(result, err, r.baseURL)
	}
	defer response.Body.Close()
	result.HTTPStatus = response.StatusCode

	rawBody, err := io.ReadAll(io.LimitReader(response.Body, 8<<20))
	if err != nil {
		return failedStep(result, err, r.baseURL)
	}
	var decoded any
	if len(bytes.TrimSpace(rawBody)) > 0 {
		if err := json.Unmarshal(rawBody, &decoded); err != nil {
			result.Status = "failed"
			result.Error = "response body is not valid JSON"
			return result
		}
		result.Response = sanitize(decoded)
	}

	for name, capturePath := range step.Capture {
		value, found := lookup(decoded, capturePath)
		if !found {
			result.Status = "failed"
			result.Checks = append(result.Checks, CheckResult{
				Type: "capture", Path: capturePath, Expected: "present",
				Actual: "<missing>", Passed: false,
			})
			continue
		}
		r.vars.Set(name, value)
		if !isSecretName(name) {
			result.Captured = append(result.Captured, name)
		}
	}
	sort.Strings(result.Captured)

	for _, assertion := range step.Expect {
		check := EvaluateAssertion(assertion, response.StatusCode, response.Header, decoded, r.vars)
		check.Expected = sanitize(check.Expected)
		check.Actual = sanitize(check.Actual)
		result.Checks = append(result.Checks, check)
		if !check.Passed {
			result.Status = "failed"
		}
	}
	return result
}

func (r *Runner) resolveAuth(raw string) (string, error) {
	if value, ok := r.vars.Get(raw); ok {
		token, ok := value.(string)
		if !ok {
			return "", fmt.Errorf("auth variable %q is not a string", raw)
		}
		return token, nil
	}
	return resolveString(raw, r.vars)
}

func failedStep(result StepResult, err error, baseURL string) StepResult {
	result.Status = "failed"
	message := err.Error()
	if baseURL != "" {
		message = strings.ReplaceAll(message, baseURL, "<loopback-base-url>")
	}
	result.Error = message
	return result
}

func NewReport(contract *Contract) *Report {
	return &Report{
		SchemaVersion:   1,
		Contract:        contract.Name,
		ContractVersion: contract.ContractVersion,
		APIVersion:      contract.APIVersion,
		Runner:          "tools/sync-contract-runner",
		Environment: Environment{
			Server:   contract.Runtime.Server,
			Database: contract.Runtime.Database,
			Port:     contract.Runtime.Port,
			Accounts: contract.Runtime.Accounts,
			Cleanup:  contract.Runtime.Cleanup,
		},
		Summary:             Summary{Result: "not-run"},
		KnownDeviations:     contract.KnownDeviations,
		ImplementationNotes: contract.ImplementationNotes,
	}
}

func Summarize(scenarios []ScenarioResult) Summary {
	summary := Summary{Scenarios: len(scenarios), Result: "passed"}
	for _, scenario := range scenarios {
		if scenario.Status == "passed" {
			summary.ScenariosPassed++
		} else {
			summary.ScenariosFailed++
			summary.Result = "failed"
		}
		for _, step := range scenario.Steps {
			summary.Steps++
			if step.Status == "passed" {
				summary.StepsPassed++
			} else {
				summary.StepsFailed++
			}
		}
	}
	return summary
}

func RunContract(contract *Contract) (*Report, error) {
	report := NewReport(contract)
	previousLogWriter := log.Writer()
	log.SetOutput(io.Discard)
	defer log.SetOutput(previousLogWriter)

	tempDir, err := os.MkdirTemp("", "qinghui-sync-contract-")
	if err != nil {
		report.Summary.Result = "failed"
		report.SetupError = "temporary directory creation failed"
		return report, err
	}
	databasePath := filepath.Join(tempDir, "qinghui.db")
	var sqlDB interface{ Close() error }
	var server *httptest.Server
	cleanup := func() {
		if server != nil {
			server.Close()
			report.Cleanup.ServerClosed = true
		}
		if sqlDB != nil {
			if err := sqlDB.Close(); err == nil {
				report.Cleanup.DatabaseClosed = true
			}
		}
		if err := os.RemoveAll(tempDir); err == nil {
			report.Cleanup.TempDirectoryRemoved = true
		}
		if _, err := os.Stat(databasePath); os.IsNotExist(err) {
			report.Cleanup.TempDatabaseRemoved = true
		}
	}
	defer cleanup()

	database, err := store.Open("sqlite://" + databasePath)
	if err != nil {
		report.Summary.Result = "failed"
		report.SetupError = "temporary SQLite open failed"
		return report, err
	}
	rawSQLDB, err := database.DB()
	if err != nil {
		report.Summary.Result = "failed"
		report.SetupError = "temporary SQLite handle failed"
		return report, err
	}
	sqlDB = rawSQLDB

	if err := store.Migrate(database); err != nil {
		report.Summary.Result = "failed"
		report.SetupError = "temporary SQLite migration failed"
		return report, err
	}
	location, err := time.LoadLocation("Asia/Shanghai")
	if err != nil {
		report.Summary.Result = "failed"
		report.SetupError = "timezone load failed"
		return report, err
	}
	cfg := config.Config{
		DatabaseURL:        "sqlite://" + databasePath,
		WorkspaceID:        "ws_default",
		Timezone:           location,
		TimezoneName:       "Asia/Shanghai",
		SecretMaterial:     "sync-contract-local-only",
		AllowRegistration:  true,
		SessionDays:        1,
		ExternalSyncEvery:  time.Hour,
		ExternalSyncOnBoot: false,
	}
	manager := &external.Manager{
		DB: database, Box: secure.New(cfg.SecretMaterial), Timezone: cfg.TimezoneName,
	}
	if err := httpapi.EnsureWorkspace(database, cfg, manager); err != nil {
		report.Summary.Result = "failed"
		report.SetupError = "temporary workspace initialization failed"
		return report, err
	}

	server = httptest.NewServer(httpapi.New(database, cfg, manager))
	runtime := map[string]any{
		"accountAEmail":    "sync-contract-a-" + randomHex(6) + "@example.invalid",
		"accountAPassword": randomToken(24),
		"accountBEmail":    "sync-contract-b-" + randomHex(6) + "@example.invalid",
		"accountBPassword": randomToken(24),
	}
	runner := NewRunner(server.URL, NewVariables(contract.Fixtures, runtime))
	report.Scenarios = runner.Run(contract)
	report.Summary = Summarize(report.Scenarios)
	return report, nil
}

func WriteReport(path string, report *Report) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return fmt.Errorf("create report directory: %w", err)
	}
	raw, err := json.MarshalIndent(report, "", "  ")
	if err != nil {
		return fmt.Errorf("encode report: %w", err)
	}
	raw = append(raw, '\n')
	temp, err := os.CreateTemp(filepath.Dir(path), ".sync-contract-report-*.tmp")
	if err != nil {
		return fmt.Errorf("create report file: %w", err)
	}
	tempName := temp.Name()
	defer os.Remove(tempName)
	if _, err := temp.Write(raw); err != nil {
		_ = temp.Close()
		return fmt.Errorf("write report: %w", err)
	}
	if err := temp.Chmod(0o644); err != nil {
		_ = temp.Close()
		return fmt.Errorf("chmod report: %w", err)
	}
	if err := temp.Close(); err != nil {
		return fmt.Errorf("close report: %w", err)
	}
	if err := os.Rename(tempName, path); err != nil {
		return fmt.Errorf("replace report: %w", err)
	}
	return nil
}

func randomHex(bytesCount int) string {
	raw := make([]byte, bytesCount)
	if _, err := rand.Read(raw); err != nil {
		panic(err)
	}
	return hex.EncodeToString(raw)
}

func randomToken(bytesCount int) string {
	raw := make([]byte, bytesCount)
	if _, err := rand.Read(raw); err != nil {
		panic(err)
	}
	return base64.RawURLEncoding.EncodeToString(raw)
}
