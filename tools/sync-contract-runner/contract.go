package synccontract

import (
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"reflect"
	"regexp"
	"strconv"
	"strings"
)

type Contract struct {
	SchemaVersion       int              `json:"schemaVersion"`
	Name                string           `json:"name"`
	ContractVersion     int              `json:"contractVersion"`
	APIVersion          string           `json:"apiVersion"`
	Description         string           `json:"description"`
	Source              string           `json:"source"`
	Runtime             Runtime          `json:"runtime"`
	Fixtures            map[string]any   `json:"fixtures"`
	Scenarios           []Scenario       `json:"scenarios"`
	KnownDeviations     []KnownDeviation `json:"knownDeviations,omitempty"`
	ImplementationNotes []string         `json:"implementationNotes,omitempty"`
}

type Runtime struct {
	Server   string `json:"server"`
	Database string `json:"database"`
	Port     string `json:"port"`
	Accounts string `json:"accounts"`
	Cleanup  string `json:"cleanup"`
}

type Scenario struct {
	ID              string   `json:"id"`
	Title           string   `json:"title"`
	ClientSemantics []string `json:"clientSemantics,omitempty"`
	Steps           []Step   `json:"steps"`
}

type Step struct {
	ID          string            `json:"id"`
	Description string            `json:"description"`
	Method      string            `json:"method"`
	Path        string            `json:"path"`
	Auth        string            `json:"auth,omitempty"`
	Headers     map[string]string `json:"headers,omitempty"`
	Body        any               `json:"body,omitempty"`
	Capture     map[string]string `json:"capture,omitempty"`
	Expect      []Assertion       `json:"expect"`
}

type Assertion struct {
	Type  string `json:"type"`
	Path  string `json:"path,omitempty"`
	Name  string `json:"name,omitempty"`
	Value any    `json:"value,omitempty"`
}

type KnownDeviation struct {
	ID                 string `json:"id"`
	Document           string `json:"document"`
	Description        string `json:"description"`
	ExpectedByDocument any    `json:"expectedByDocument,omitempty"`
	Observed           any    `json:"observed,omitempty"`
	ContractHandling   string `json:"contractHandling,omitempty"`
	ClientGuidance     string `json:"clientGuidance,omitempty"`
	ScenarioID         string `json:"scenarioId,omitempty"`
	StepID             string `json:"stepId,omitempty"`
}

type CheckResult struct {
	Type     string `json:"type"`
	Path     string `json:"path,omitempty"`
	Name     string `json:"name,omitempty"`
	Expected any    `json:"expected,omitempty"`
	Actual   any    `json:"actual,omitempty"`
	Passed   bool   `json:"passed"`
	Error    string `json:"error,omitempty"`
}

var placeholderPattern = regexp.MustCompile(`\$\{([^}]+)\}`)
var emailPattern = regexp.MustCompile(`[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}`)

var supportedAssertions = map[string]bool{
	"status":             true,
	"errorCode":          true,
	"equals":             true,
	"notEquals":          true,
	"exists":             true,
	"missing":            true,
	"null":               true,
	"notNull":            true,
	"type":               true,
	"length":             true,
	"arrayContains":      true,
	"arrayItemsHaveKeys": true,
	"keys":               true,
	"nonEmpty":           true,
	"greaterThan":        true,
	"headerEquals":       true,
	"headerExists":       true,
}

func LoadContract(path string) (*Contract, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, fmt.Errorf("read contract: %w", err)
	}
	var contract Contract
	if err := json.Unmarshal(raw, &contract); err != nil {
		return nil, fmt.Errorf("decode contract: %w", err)
	}
	if contract.SchemaVersion != 1 {
		return nil, fmt.Errorf("unsupported contract schemaVersion %d", contract.SchemaVersion)
	}
	if strings.TrimSpace(contract.Name) == "" {
		return nil, fmt.Errorf("contract name is required")
	}
	if len(contract.Scenarios) == 0 {
		return nil, fmt.Errorf("contract has no scenarios")
	}
	scenarioIDs := map[string]bool{}
	stepIDs := map[string]bool{}
	for _, scenario := range contract.Scenarios {
		if strings.TrimSpace(scenario.ID) == "" {
			return nil, fmt.Errorf("scenario id is required")
		}
		if scenarioIDs[scenario.ID] {
			return nil, fmt.Errorf("duplicate scenario id %q", scenario.ID)
		}
		scenarioIDs[scenario.ID] = true
		if len(scenario.Steps) == 0 {
			return nil, fmt.Errorf("scenario %q has no steps", scenario.ID)
		}
		for _, step := range scenario.Steps {
			if strings.TrimSpace(step.ID) == "" {
				return nil, fmt.Errorf("scenario %q has a step without id", scenario.ID)
			}
			if stepIDs[step.ID] {
				return nil, fmt.Errorf("duplicate step id %q", step.ID)
			}
			stepIDs[step.ID] = true
			if strings.TrimSpace(step.Method) == "" || strings.TrimSpace(step.Path) == "" {
				return nil, fmt.Errorf("step %q must define method and path", step.ID)
			}
			if len(step.Expect) == 0 {
				return nil, fmt.Errorf("step %q must define expectations", step.ID)
			}
			for _, assertion := range step.Expect {
				if !supportedAssertions[assertion.Type] {
					return nil, fmt.Errorf("step %q uses unsupported assertion %q", step.ID, assertion.Type)
				}
			}
		}
	}
	return &contract, nil
}

type Variables struct {
	values map[string]any
}

func NewVariables(fixtures map[string]any, runtime map[string]any) *Variables {
	return &Variables{values: map[string]any{
		"fixtures": fixtures,
		"runtime":  runtime,
	}}
}

func (v *Variables) Get(path string) (any, bool) {
	return lookup(v.values, path)
}

func (v *Variables) Set(name string, value any) {
	v.values[name] = value
}

func lookup(root any, path string) (any, bool) {
	if path == "" || path == "$" {
		return root, true
	}
	tokens, err := pathTokens(path)
	if err != nil {
		return nil, false
	}
	current := root
	for _, token := range tokens {
		switch node := current.(type) {
		case map[string]any:
			value, ok := node[token]
			if !ok {
				return nil, false
			}
			current = value
		case []any:
			index, err := strconv.Atoi(token)
			if err != nil || index < 0 || index >= len(node) {
				return nil, false
			}
			current = node[index]
		default:
			return nil, false
		}
	}
	return current, true
}

func pathTokens(path string) ([]string, error) {
	var tokens []string
	for index := 0; index < len(path); {
		switch path[index] {
		case '.':
			index++
		case '[':
			end := strings.IndexByte(path[index:], ']')
			if end < 0 {
				return nil, fmt.Errorf("invalid path %q", path)
			}
			token := strings.TrimSpace(path[index+1 : index+end])
			if token == "" {
				return nil, fmt.Errorf("invalid path %q", path)
			}
			tokens = append(tokens, token)
			index += end + 1
		default:
			start := index
			for index < len(path) && path[index] != '.' && path[index] != '[' {
				index++
			}
			tokens = append(tokens, path[start:index])
		}
	}
	return tokens, nil
}

func resolveString(value string, vars *Variables) (string, error) {
	var resolveErr error
	resolved := placeholderPattern.ReplaceAllStringFunc(value, func(match string) string {
		parts := placeholderPattern.FindStringSubmatch(match)
		got, ok := vars.Get(parts[1])
		if !ok {
			if resolveErr == nil {
				resolveErr = fmt.Errorf("missing variable %q", parts[1])
			}
			return match
		}
		return fmt.Sprint(got)
	})
	if resolveErr != nil {
		return "", resolveErr
	}
	return resolved, nil
}

func resolveValue(value any, vars *Variables) (any, error) {
	switch typed := value.(type) {
	case string:
		matches := placeholderPattern.FindStringSubmatch(typed)
		if len(matches) == 2 && matches[0] == typed {
			got, ok := vars.Get(matches[1])
			if !ok {
				return nil, fmt.Errorf("missing variable %q", matches[1])
			}
			return got, nil
		}
		return resolveString(typed, vars)
	case []any:
		resolved := make([]any, 0, len(typed))
		for _, item := range typed {
			value, err := resolveValue(item, vars)
			if err != nil {
				return nil, err
			}
			resolved = append(resolved, value)
		}
		return resolved, nil
	case map[string]any:
		resolved := make(map[string]any, len(typed))
		for key, item := range typed {
			value, err := resolveValue(item, vars)
			if err != nil {
				return nil, err
			}
			resolved[key] = value
		}
		return resolved, nil
	default:
		return value, nil
	}
}

func numeric(value any) (float64, bool) {
	switch typed := value.(type) {
	case float64:
		return typed, true
	case float32:
		return float64(typed), true
	case int:
		return float64(typed), true
	case int8:
		return float64(typed), true
	case int16:
		return float64(typed), true
	case int32:
		return float64(typed), true
	case int64:
		return float64(typed), true
	case uint:
		return float64(typed), true
	case uint8:
		return float64(typed), true
	case uint16:
		return float64(typed), true
	case uint32:
		return float64(typed), true
	case uint64:
		return float64(typed), true
	case json.Number:
		parsed, err := typed.Float64()
		return parsed, err == nil
	default:
		return 0, false
	}
}

func normalizeJSON(value any) any {
	switch typed := value.(type) {
	case map[string]any:
		normalized := make(map[string]any, len(typed))
		for key, item := range typed {
			normalized[key] = normalizeJSON(item)
		}
		return normalized
	case []any:
		normalized := make([]any, 0, len(typed))
		for _, item := range typed {
			normalized = append(normalized, normalizeJSON(item))
		}
		return normalized
	default:
		if number, ok := numeric(value); ok {
			return number
		}
		return value
	}
}

func valuesEqual(left, right any) bool {
	return reflect.DeepEqual(normalizeJSON(left), normalizeJSON(right))
}

func valueType(value any) string {
	switch value.(type) {
	case nil:
		return "null"
	case string:
		return "string"
	case bool:
		return "boolean"
	case []any:
		return "array"
	case map[string]any:
		return "object"
	default:
		if _, ok := numeric(value); ok {
			return "number"
		}
		return fmt.Sprintf("%T", value)
	}
}

func valueLength(value any) (int, bool) {
	switch typed := value.(type) {
	case string:
		return len([]rune(typed)), true
	case []any:
		return len(typed), true
	case map[string]any:
		return len(typed), true
	default:
		return 0, false
	}
}

func nonEmpty(value any) bool {
	if text, ok := value.(string); ok {
		return strings.TrimSpace(text) != ""
	}
	length, ok := valueLength(value)
	return ok && length > 0
}

func stringList(value any) ([]string, bool) {
	switch typed := value.(type) {
	case []string:
		return typed, true
	case []any:
		result := make([]string, 0, len(typed))
		for _, item := range typed {
			text, ok := item.(string)
			if !ok {
				return nil, false
			}
			result = append(result, text)
		}
		return result, true
	default:
		return nil, false
	}
}

func hasKeys(value any, keys []string) bool {
	object, ok := value.(map[string]any)
	if !ok {
		return false
	}
	for _, key := range keys {
		if _, exists := object[key]; !exists {
			return false
		}
	}
	return true
}

func arrayContains(value, expected any) bool {
	array, ok := value.([]any)
	if !ok {
		return false
	}
	for _, item := range array {
		if valuesEqual(item, expected) {
			return true
		}
	}
	return false
}

func missingValue(found bool, value any) any {
	if !found {
		return "<missing>"
	}
	return value
}

func EvaluateAssertion(assertion Assertion, status int, headers http.Header, body any, vars *Variables) CheckResult {
	result := CheckResult{Type: assertion.Type, Path: assertion.Path, Name: assertion.Name}
	resolveExpected := func() (any, bool) {
		expected, err := resolveValue(assertion.Value, vars)
		if err != nil {
			result.Error = err.Error()
			return nil, false
		}
		result.Expected = expected
		return expected, true
	}

	switch assertion.Type {
	case "status":
		expected, ok := resolveExpected()
		if !ok {
			return result
		}
		result.Actual = status
		want, numericOK := numeric(expected)
		result.Passed = numericOK && int(want) == status
	case "errorCode":
		if result.Path == "" {
			result.Path = "error.code"
		}
		expected, ok := resolveExpected()
		if !ok {
			return result
		}
		actual, found := lookup(body, result.Path)
		result.Actual = missingValue(found, actual)
		result.Passed = found && valuesEqual(actual, expected)
	case "equals", "notEquals":
		expected, ok := resolveExpected()
		if !ok {
			return result
		}
		actual, found := lookup(body, assertion.Path)
		result.Actual = missingValue(found, actual)
		equal := found && valuesEqual(actual, expected)
		if assertion.Type == "notEquals" {
			result.Passed = !found || !equal
		} else {
			result.Passed = equal
		}
	case "exists":
		actual, found := lookup(body, assertion.Path)
		result.Expected = true
		result.Actual = found
		result.Passed = found
		_ = actual
	case "missing":
		_, found := lookup(body, assertion.Path)
		result.Expected = false
		result.Actual = found
		result.Passed = !found
	case "null":
		actual, found := lookup(body, assertion.Path)
		result.Expected = nil
		result.Actual = missingValue(found, actual)
		result.Passed = found && actual == nil
	case "notNull":
		actual, found := lookup(body, assertion.Path)
		result.Expected = "non-null"
		result.Actual = missingValue(found, actual)
		result.Passed = found && actual != nil
	case "type":
		expected, ok := resolveExpected()
		if !ok {
			return result
		}
		actual, found := lookup(body, assertion.Path)
		if found {
			result.Actual = valueType(actual)
		} else {
			result.Actual = "<missing>"
		}
		result.Passed = found && valuesEqual(result.Actual, expected)
	case "length":
		expected, ok := resolveExpected()
		if !ok {
			return result
		}
		actual, found := lookup(body, assertion.Path)
		length, lengthOK := valueLength(actual)
		if found && lengthOK {
			result.Actual = length
		} else {
			result.Actual = "<missing>"
		}
		want, numericOK := numeric(expected)
		result.Passed = found && lengthOK && numericOK && length == int(want)
	case "arrayContains":
		expected, ok := resolveExpected()
		if !ok {
			return result
		}
		actual, found := lookup(body, assertion.Path)
		result.Actual = missingValue(found, actual)
		result.Passed = found && arrayContains(actual, expected)
	case "arrayItemsHaveKeys":
		expected, ok := resolveExpected()
		if !ok {
			return result
		}
		keys, keysOK := stringList(expected)
		actual, found := lookup(body, assertion.Path)
		result.Actual = missingValue(found, actual)
		passed := found && keysOK
		if passed {
			array, arrayOK := actual.([]any)
			passed = arrayOK
			for _, item := range array {
				if !hasKeys(item, keys) {
					passed = false
					break
				}
			}
		}
		result.Passed = passed
	case "keys":
		expected, ok := resolveExpected()
		if !ok {
			return result
		}
		keys, keysOK := stringList(expected)
		actual, found := lookup(body, assertion.Path)
		result.Actual = missingValue(found, actual)
		result.Passed = found && keysOK && hasKeys(actual, keys)
	case "nonEmpty":
		actual, found := lookup(body, assertion.Path)
		result.Expected = "non-empty"
		result.Actual = missingValue(found, actual)
		result.Passed = found && nonEmpty(actual)
	case "greaterThan":
		expected, ok := resolveExpected()
		if !ok {
			return result
		}
		actual, found := lookup(body, assertion.Path)
		result.Actual = missingValue(found, actual)
		actualNumber, actualOK := numeric(actual)
		expectedNumber, expectedOK := numeric(expected)
		result.Passed = found && actualOK && expectedOK && actualNumber > expectedNumber
	case "headerEquals":
		expected, ok := resolveExpected()
		if !ok {
			return result
		}
		result.Actual = headers.Get(assertion.Name)
		result.Passed = valuesEqual(result.Actual, expected)
	case "headerExists":
		result.Expected = true
		result.Actual = headers.Get(assertion.Name)
		result.Passed = strings.TrimSpace(headers.Get(assertion.Name)) != ""
	default:
		result.Error = fmt.Sprintf("unsupported assertion %q", assertion.Type)
	}
	return result
}

func sanitize(value any) any {
	switch typed := value.(type) {
	case map[string]any:
		result := make(map[string]any, len(typed))
		for key, item := range typed {
			lower := strings.ToLower(key)
			switch {
			case lower == "email":
				result[key] = "<redacted-email>"
			case lower == "session":
				result[key] = "<redacted-session>"
			case containsAny(lower, "password", "token", "authorization", "cookie", "secret"):
				result[key] = "<redacted>"
			default:
				result[key] = sanitize(item)
			}
		}
		return result
	case []any:
		result := make([]any, 0, len(typed))
		for _, item := range typed {
			result = append(result, sanitize(item))
		}
		return result
	case string:
		if emailPattern.MatchString(typed) {
			return "<redacted-email>"
		}
		return typed
	default:
		return value
	}
}

func containsAny(value string, needles ...string) bool {
	for _, needle := range needles {
		if strings.Contains(value, needle) {
			return true
		}
	}
	return false
}

func isSecretName(name string) bool {
	return containsAny(strings.ToLower(name), "password", "token", "authorization", "cookie", "secret", "session", "email")
}
