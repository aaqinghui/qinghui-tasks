package httpapi

import (
	"net/http"
	"net/http/cookiejar"
	"strings"
	"testing"
	"time"
)

func TestAdminSessionAuditAndDeviceLogin(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	jar, err := cookiejar.New(nil)
	if err != nil {
		t.Fatal(err)
	}
	client := &http.Client{Jar: jar}

	status, loginBody, raw := requestJSON(t, client, http.MethodPost,
		server.URL+"/admin/api/v1/auth/login",
		map[string]any{"email": "test@example.com", "password": "secret123"}, nil)
	if status != http.StatusOK {
		t.Fatalf("admin login = %d %s", status, raw)
	}
	csrf, _ := loginBody["csrfToken"].(string)
	if csrf == "" {
		t.Fatalf("missing csrf token: %s", raw)
	}

	status, me, raw := requestJSON(t, client, http.MethodGet,
		server.URL+"/v1/me", nil, map[string]string{
			"Authorization":     "Bearer secret",
			"X-Qinghui-Client":  "cli",
			"X-Qinghui-Command": "task.add",
			"X-Qinghui-Version": "0.3.0-test",
			"X-Device-Id":       "agent-test",
		})
	if status != http.StatusOK {
		t.Fatalf("authenticated request = %d %s", status, raw)
	}
	if me["email"] != "test@example.com" {
		t.Fatalf("unexpected me: %#v", me)
	}

	from := time.Now().UTC().AddDate(0, 0, -1).Format("2006-01-02")
	to := time.Now().UTC().AddDate(0, 0, 2).Format("2006-01-02")
	rangeQuery := "?from=" + from + "&to=" + to

	status, overview, raw := requestJSON(t, client, http.MethodGet,
		server.URL+"/admin/api/v1/overview"+rangeQuery, nil, nil)
	if status != http.StatusOK {
		t.Fatalf("overview = %d %s", status, raw)
	}
	cli, _ := overview["cli"].(map[string]any)
	if cli["calls"].(float64) < 1 {
		t.Fatalf("audit calls = %#v", overview)
	}

	status, invocations, raw := requestJSON(t, client, http.MethodGet,
		server.URL+"/admin/api/v1/cli-invocations"+rangeQuery, nil, nil)
	if status != http.StatusOK {
		t.Fatalf("cli invocations = %d %s", status, raw)
	}
	items, _ := invocations["items"].([]any)
	if len(items) == 0 {
		t.Fatalf("expected CLI audit event: %s", raw)
	}
	found := false
	for _, rawItem := range items {
		item, _ := rawItem.(map[string]any)
		if item["command"] == "task.add" && item["deviceId"] == "agent-test" {
			found = true
		}
	}
	if !found {
		t.Fatalf("expected task.add audit event: %s", raw)
	}

	status, _, raw = requestJSON(t, client, http.MethodPost,
		server.URL+"/admin/api/v1/auth/logout", nil,
		map[string]string{"X-CSRF-Token": csrf})
	if status != http.StatusNoContent {
		t.Fatalf("admin logout = %d %s", status, raw)
	}

	status, start, raw := requestJSON(t, client, http.MethodPost,
		server.URL+"/v1/auth/device/start",
		map[string]any{"clientKind": "cli", "deviceId": "device-e2e", "deviceName": "Agent E2E"},
		map[string]string{"Authorization": ""})
	if status != http.StatusOK {
		t.Fatalf("device start = %d %s", status, raw)
	}
	userCode, _ := start["userCode"].(string)
	deviceCode, _ := start["deviceCode"].(string)
	if userCode == "" || deviceCode == "" {
		t.Fatalf("device start missing codes: %s", raw)
	}
	status, _, raw = requestJSON(t, client, http.MethodPost,
		server.URL+"/v1/auth/device/approve",
		map[string]any{
			"userCode": userCode, "email": "test@example.com", "password": "secret123",
		},
		map[string]string{"Authorization": ""})
	if status != http.StatusOK {
		t.Fatalf("device approve = %d %s", status, raw)
	}
	status, tokenResponse, raw := requestJSON(t, client, http.MethodPost,
		server.URL+"/v1/auth/device/token",
		map[string]any{"deviceCode": deviceCode},
		map[string]string{"Authorization": ""})
	if status != http.StatusOK {
		t.Fatalf("device token = %d %s", status, raw)
	}
	if token, _ := tokenResponse["token"].(string); token == "" {
		t.Fatalf("device token response missing token: %s", raw)
	}
}

func TestAdminRejectsNonAdmin(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()

	status, registered, raw := requestJSON(t, client, http.MethodPost,
		server.URL+"/v1/auth/register",
		map[string]any{"email": "user@example.com", "password": "secret123", "displayName": "User"},
		map[string]string{"Authorization": ""})
	if status != http.StatusCreated {
		t.Fatalf("register = %d %s", status, raw)
	}
	if !strings.Contains(raw, "user@example.com") {
		t.Fatalf("unexpected register response: %s", raw)
	}
	_ = registered
	status, _, raw = requestJSON(t, client, http.MethodPost,
		server.URL+"/admin/api/v1/auth/login",
		map[string]any{"email": "user@example.com", "password": "secret123"}, nil)
	if status != http.StatusForbidden {
		t.Fatalf("non-admin login = %d %s", status, raw)
	}
}
