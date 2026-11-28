package api

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"testing"
	"time"
)

func TestClientHeadersAndErrorEnvelope(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("X-Qinghui-Command") != "task.add" {
			t.Errorf("command header = %q", r.Header.Get("X-Qinghui-Command"))
		}
		if r.Header.Get("X-Device-Id") != "agent-test" {
			t.Errorf("device header = %q", r.Header.Get("X-Device-Id"))
		}
		if r.Header.Get("Authorization") != "Bearer token" {
			t.Errorf("auth header = %q", r.Header.Get("Authorization"))
		}
		if r.Header.Get("Idempotency-Key") != "key-1" {
			t.Errorf("idempotency header = %q", r.Header.Get("Idempotency-Key"))
		}
		if r.Header.Get("X-Request-Id") == "" {
			t.Error("missing request id")
		}
		if r.URL.Path != "/prefix/v1/tasks" {
			t.Errorf("path = %q", r.URL.Path)
		}
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusCreated)
		_ = json.NewEncoder(w).Encode(map[string]any{"task": map[string]any{"id": "task_1"}})
	}))
	defer server.Close()
	client := NewClient(server.URL+"/prefix", "token", "agent-test", "0.3.0", time.Second).
		WithCommand("task.add")
	var response map[string]any
	if err := client.Post(context.Background(), "/v1/tasks", map[string]any{"title": "x"}, "key-1", &response); err != nil {
		t.Fatal(err)
	}
	if response["task"] == nil {
		t.Fatalf("response = %#v", response)
	}
}

func TestClientAPIError(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusConflict)
		_, _ = w.Write([]byte(`{"error":{"code":"CONFLICT","message":"版本冲突","requestId":"req_test"}}`))
	}))
	defer server.Close()
	client := NewClient(server.URL, "", "agent-test", "0.3.0", time.Second)
	_, err := client.Do(context.Background(), http.MethodGet, "/v1/tasks", url.Values{}, nil, "")
	apiErr, ok := err.(*APIError)
	if !ok || apiErr.Status != http.StatusConflict || apiErr.Code != "CONFLICT" || apiErr.RequestID != "req_test" {
		t.Fatalf("error = %#v", err)
	}
}
