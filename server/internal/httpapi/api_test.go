package httpapi

import (
	"bytes"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"reflect"
	"strings"
	"testing"
	"time"

	"github.com/qinghui/tasks-server/internal/config"
	"github.com/qinghui/tasks-server/internal/external"
	"github.com/qinghui/tasks-server/internal/secure"
	"github.com/qinghui/tasks-server/internal/store"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)

// Each test gets its own temporary SQLite database and HTTP server so auth, workspace
// isolation and revision state cannot leak between cases.
func newTestAPI(t *testing.T) (*httptest.Server, func()) {
	t.Helper()
	server, _, closeServer := newTestAPIWithDB(t)
	return server, closeServer
}

func newTestAPIWithDB(t *testing.T) (*httptest.Server, *gorm.DB, func()) {
	t.Helper()
	path := filepath.Join(t.TempDir(), "qinghui.db")
	db, err := store.Open("sqlite://" + path)
	if err != nil {
		t.Fatal(err)
	}
	if err := store.Migrate(db); err != nil {
		t.Fatal(err)
	}
	cfg := config.Config{
		DatabaseURL: "sqlite://" + path, WorkspaceID: "ws_default",
		Timezone: mustLocation("Asia/Shanghai"), TimezoneName: "Asia/Shanghai",
		SecretMaterial: "test-secret", AllowRegistration: true, SessionDays: 30,
		ExternalSyncEvery: time.Hour, ExternalSyncOnBoot: false,
	}
	manager := &external.Manager{DB: db, Box: secure.New(cfg.SecretMaterial), Timezone: cfg.TimezoneName}
	if err := EnsureWorkspace(db, cfg, manager); err != nil {
		t.Fatal(err)
	}
	now := time.Now().UTC()
	passwordHash, err := bcrypt.GenerateFromPassword([]byte("secret123"), 12)
	if err != nil {
		t.Fatal(err)
	}
	user := store.User{
		ID: "user_test", Email: "test@example.com", DisplayName: "Test User",
		PasswordHash: string(passwordHash), Status: "active",
		InstanceRole: store.InstanceRoleAdmin, CreatedAt: now, UpdatedAt: now,
	}
	if err := db.Create(&user).Error; err != nil {
		t.Fatal(err)
	}
	owner := user.ID
	if err := db.Model(&store.Workspace{}).Where("id = ?", cfg.WorkspaceID).
		Updates(map[string]any{"owner_user_id": owner}).Error; err != nil {
		t.Fatal(err)
	}
	if err := db.Create(&store.WorkspaceMember{
		WorkspaceID: cfg.WorkspaceID, UserID: user.ID, Role: "owner",
		CreatedAt: now, UpdatedAt: now,
	}).Error; err != nil {
		t.Fatal(err)
	}
	if err := db.Create(&store.AuthSession{
		ID: "session_test", UserID: user.ID, WorkspaceID: cfg.WorkspaceID,
		TokenHash: hashSessionToken("secret"), DeviceID: "test-device",
		DeviceName: "Test", ExpiresAt: now.Add(30 * 24 * time.Hour),
		LastUsedAt: &now, CreatedAt: now,
	}).Error; err != nil {
		t.Fatal(err)
	}
	server := httptest.NewServer(New(db, cfg, manager))
	cleanup := func() {
		server.Close()
		sqlDB, _ := db.DB()
		if sqlDB != nil {
			_ = sqlDB.Close()
		}
	}
	return server, db, cleanup
}

func requestJSON(t *testing.T, client *http.Client, method, url string, body any, headers map[string]string) (int, map[string]any, string) {
	t.Helper()
	var payload []byte
	var err error
	if body != nil {
		payload, err = json.Marshal(body)
		if err != nil {
			t.Fatal(err)
		}
	}
	request, err := http.NewRequest(method, url, bytes.NewReader(payload))
	if err != nil {
		t.Fatal(err)
	}
	if _, explicit := headers["Authorization"]; !explicit {
		request.Header.Set("Authorization", "Bearer secret")
	} else if headers["Authorization"] != "" {
		request.Header.Set("Authorization", headers["Authorization"])
	}
	request.Header.Set("X-Device-Id", "test-device")
	request.Header.Set("Content-Type", "application/json")
	for key, value := range headers {
		request.Header.Set(key, value)
	}
	response, err := client.Do(request)
	if err != nil {
		t.Fatal(err)
	}
	defer response.Body.Close()
	var raw bytes.Buffer
	_, _ = raw.ReadFrom(response.Body)
	var decoded map[string]any
	if raw.Len() > 0 {
		_ = json.Unmarshal(raw.Bytes(), &decoded)
	}
	return response.StatusCode, decoded, raw.String()
}

func TestHealthAuthenticationAndTaskLifecycle(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()

	response, err := client.Get(server.URL + "/health")
	if err != nil {
		t.Fatal(err)
	}
	_ = response.Body.Close()
	if response.StatusCode != http.StatusOK {
		t.Fatalf("health status = %d", response.StatusCode)
	}
	status, _, _ := requestJSON(t, client, http.MethodGet, server.URL+"/v1/me", nil, map[string]string{
		"Authorization": "",
	})
	if status != http.StatusUnauthorized {
		t.Fatalf("unauthorized me status = %d", status)
	}
	status, body, raw := requestJSON(t, client, http.MethodGet, server.URL+"/v1/me", nil, nil)
	if status != http.StatusOK || body["workspaceId"] != "ws_default" {
		t.Fatalf("me = %d %s", status, raw)
	}

	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/tasks", map[string]any{
		"title": "交周报", "projectId": "inbox", "dueDate": "2026-11-14",
		"dueTime": "15:00", "reminderTimes": []string{"14:30"},
		"priority": "high", "tagNames": []string{"工作"},
	}, nil)
	if status != http.StatusCreated {
		t.Fatalf("create = %d %s", status, raw)
	}
	task := body["task"].(map[string]any)
	if task["title"] != "交周报" || task["dueTime"] != "15:00" {
		t.Fatalf("task = %#v", task)
	}
	if task["allDay"] != false {
		t.Fatalf("timed task must not be all-day: %#v", task)
	}
	status, body, raw = requestJSON(t, client, http.MethodPost,
		server.URL+"/v1/tasks/"+task["id"].(string)+"/complete",
		map[string]any{"completed": true, "version": task["version"]}, nil)
	if status != http.StatusOK {
		t.Fatalf("complete = %d %s", status, raw)
	}
	if body["task"].(map[string]any)["status"] != "completed" {
		t.Fatalf("completed task = %#v", body["task"])
	}
}

func TestTaskCreateKeepsValidClientCreatedAtAndFallsBackWhenInvalid(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()

	status, body, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/tasks", map[string]any{
		"title": "客户端创建时间", "projectId": "inbox", "createdAt": "2026-12-01T08:15:00Z",
	}, nil)
	if status != http.StatusCreated {
		t.Fatalf("create = %d %s", status, raw)
	}
	task := body["task"].(map[string]any)
	if task["createdAt"] != "2026-12-01T08:15:00Z" {
		t.Fatalf("createdAt = %v, want client value", task["createdAt"])
	}

	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/tasks", map[string]any{
		"title": "非法创建时间", "projectId": "inbox", "createdAt": "not-a-timestamp",
	}, nil)
	if status != http.StatusCreated {
		t.Fatalf("create with invalid createdAt = %d %s", status, raw)
	}
	task = body["task"].(map[string]any)
	created, err := time.Parse(time.RFC3339, task["createdAt"].(string))
	if err != nil {
		t.Fatalf("fallback createdAt is not RFC3339: %v", task["createdAt"])
	}
	if time.Since(created) > time.Minute {
		t.Fatalf("fallback createdAt should be server now: %v", task["createdAt"])
	}
}

func TestRegistrationLoginAndWorkspaceIsolation(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()

	status, registered, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/auth/register", map[string]any{
		"email": "alice@example.com", "password": "alice-pass-123", "displayName": "Alice",
		"deviceName": "Alice phone",
	}, map[string]string{"Authorization": ""})
	if status != http.StatusCreated {
		t.Fatalf("register = %d %s", status, raw)
	}
	aliceToken := registered["token"].(string)
	aliceWorkspace := registered["workspace"].(map[string]any)["id"].(string)
	if aliceWorkspace == "ws_default" {
		t.Fatal("second user must receive a separate workspace")
	}
	aliceHeaders := map[string]string{"Authorization": "Bearer " + aliceToken}

	status, me, raw := requestJSON(t, client, http.MethodGet, server.URL+"/v1/me", nil, aliceHeaders)
	if status != http.StatusOK || me["email"] != "alice@example.com" || me["workspaceId"] != aliceWorkspace {
		t.Fatalf("alice me = %d %s", status, raw)
	}

	status, created, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/tasks", map[string]any{
		"title": "Alice 私有任务", "projectId": "inbox",
	}, aliceHeaders)
	if status != http.StatusCreated {
		t.Fatalf("alice create = %d %s", status, raw)
	}
	aliceTaskID := created["task"].(map[string]any)["id"].(string)

	status, defaultTasks, raw := requestJSON(t, client, http.MethodGet, server.URL+"/v1/tasks", nil, nil)
	if status != http.StatusOK {
		t.Fatalf("default tasks = %d %s", status, raw)
	}
	for _, item := range defaultTasks["tasks"].([]any) {
		if item.(map[string]any)["id"] == aliceTaskID {
			t.Fatal("default user can see another user's task")
		}
	}

	status, loggedIn, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/auth/login", map[string]any{
		"email": "ALICE@example.com", "password": "alice-pass-123", "deviceName": "Alice tablet",
	}, map[string]string{"Authorization": ""})
	if status != http.StatusOK {
		t.Fatalf("login = %d %s", status, raw)
	}
	loginToken := loggedIn["token"].(string)
	if loginToken == aliceToken {
		t.Fatal("login must create a new session token")
	}

	status, _, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/auth/logout", nil, aliceHeaders)
	if status != http.StatusNoContent {
		t.Fatalf("logout = %d %s", status, raw)
	}
	status, _, _ = requestJSON(t, client, http.MethodGet, server.URL+"/v1/me", nil, aliceHeaders)
	if status != http.StatusUnauthorized {
		t.Fatalf("revoked session status = %d", status)
	}
	status, _, raw = requestJSON(t, client, http.MethodGet, server.URL+"/v1/me", nil, map[string]string{
		"Authorization": "Bearer " + loginToken,
	})
	if status != http.StatusOK {
		t.Fatalf("other session should remain valid: %d %s", status, raw)
	}

	status, _, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/auth/change-password", map[string]any{
		"currentPassword": "alice-pass-123",
		"newPassword":     "alice-pass-456",
	}, map[string]string{"Authorization": "Bearer " + loginToken})
	if status != http.StatusNoContent {
		t.Fatalf("change password = %d %s", status, raw)
	}
	status, _, _ = requestJSON(t, client, http.MethodGet, server.URL+"/v1/me", nil, map[string]string{
		"Authorization": "Bearer " + loginToken,
	})
	if status != http.StatusUnauthorized {
		t.Fatalf("change password must revoke all sessions, got %d", status)
	}
	status, _, _ = requestJSON(t, client, http.MethodPost, server.URL+"/v1/auth/login", map[string]any{
		"email": "alice@example.com", "password": "alice-pass-123",
	}, map[string]string{"Authorization": ""})
	if status != http.StatusUnauthorized {
		t.Fatalf("old password should fail, got %d", status)
	}
	status, _, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/auth/login", map[string]any{
		"email": "alice@example.com", "password": "alice-pass-456",
	}, map[string]string{"Authorization": ""})
	if status != http.StatusOK {
		t.Fatalf("new password login = %d %s", status, raw)
	}

	for attempt := 1; attempt <= 8; attempt++ {
		status, _, _ = requestJSON(t, client, http.MethodPost, server.URL+"/v1/auth/login", map[string]any{
			"email": "nobody@example.com", "password": "wrong-password",
		}, map[string]string{"Authorization": ""})
		if status != http.StatusUnauthorized {
			t.Fatalf("failed login %d = %d", attempt, status)
		}
	}
	status, _, _ = requestJSON(t, client, http.MethodPost, server.URL+"/v1/auth/login", map[string]any{
		"email": "nobody@example.com", "password": "wrong-password",
	}, map[string]string{"Authorization": ""})
	if status != http.StatusTooManyRequests {
		t.Fatalf("rate limited login = %d", status)
	}
}

func TestFirstRegistrationClaimsDefaultWorkspaceAndRegistrationPolicy(t *testing.T) {
	path := filepath.Join(t.TempDir(), "qinghui.db")
	database, err := store.Open("sqlite://" + path)
	if err != nil {
		t.Fatal(err)
	}
	defer func() {
		sqlDB, _ := database.DB()
		if sqlDB != nil {
			_ = sqlDB.Close()
		}
	}()
	if err := store.Migrate(database); err != nil {
		t.Fatal(err)
	}
	cfg := config.Config{
		DatabaseURL: "sqlite://" + path, WorkspaceID: "ws_default",
		Timezone: mustLocation("Asia/Shanghai"), TimezoneName: "Asia/Shanghai",
		SecretMaterial: "test-secret", AllowRegistration: true, SessionDays: 30,
		ExternalSyncEvery: time.Hour, ExternalSyncOnBoot: false,
	}
	manager := &external.Manager{DB: database, Box: secure.New(cfg.SecretMaterial), Timezone: cfg.TimezoneName}
	if err := EnsureWorkspace(database, cfg, manager); err != nil {
		t.Fatal(err)
	}
	server := httptest.NewServer(New(database, cfg, manager))
	defer server.Close()
	client := server.Client()

	status, registered, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/auth/register", map[string]any{
		"email": "first@example.com", "password": "first-pass-123", "displayName": "First",
	}, map[string]string{"Authorization": ""})
	if status != http.StatusCreated {
		t.Fatalf("first register = %d %s", status, raw)
	}
	if workspace := registered["workspace"].(map[string]any)["id"]; workspace != "ws_default" {
		t.Fatalf("first registration workspace = %v", workspace)
	}
	userID := registered["user"].(map[string]any)["id"].(string)
	var workspace store.Workspace
	if err := database.Where("id = ?", "ws_default").First(&workspace).Error; err != nil {
		t.Fatal(err)
	}
	if workspace.OwnerUserID == nil || *workspace.OwnerUserID != userID {
		t.Fatalf("workspace owner = %v, want %s", workspace.OwnerUserID, userID)
	}
	var members int64
	database.Model(&store.WorkspaceMember{}).Where("workspace_id = ?", "ws_default").Count(&members)
	if members != 1 {
		t.Fatalf("workspace members = %d", members)
	}

	closedCfg := cfg
	closedCfg.AllowRegistration = false
	closedServer := httptest.NewServer(New(database, closedCfg, manager))
	defer closedServer.Close()
	status, _, raw = requestJSON(t, closedServer.Client(), http.MethodPost, closedServer.URL+"/v1/auth/register", map[string]any{
		"email": "closed@example.com", "password": "closed-pass-123", "displayName": "Closed",
	}, map[string]string{"Authorization": ""})
	if status != http.StatusForbidden || !strings.Contains(raw, "REGISTRATION_CLOSED") {
		t.Fatalf("closed registration = %d %s", status, raw)
	}
}

func TestVersionAndParentValidation(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()

	status, body, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/tasks",
		map[string]any{"title": "父任务"}, nil)
	if status != http.StatusCreated {
		t.Fatalf("create parent = %d %s", status, raw)
	}
	parent := body["task"].(map[string]any)
	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/tasks",
		map[string]any{"title": "子任务", "parentId": parent["id"]}, nil)
	if status != http.StatusCreated {
		t.Fatalf("create child = %d %s", status, raw)
	}
	child := body["task"].(map[string]any)
	status, body, _ = requestJSON(t, client, http.MethodPatch,
		server.URL+"/v1/tasks/"+parent["id"].(string),
		map[string]any{"parentId": child["id"], "version": parent["version"]}, nil)
	if status != http.StatusBadRequest {
		t.Fatalf("cycle status = %d", status)
	}
	if body["error"].(map[string]any)["code"] != "INVARIANT" {
		t.Fatalf("cycle body = %#v", body)
	}
	status, _, _ = requestJSON(t, client, http.MethodPatch,
		server.URL+"/v1/tasks/"+parent["id"].(string),
		map[string]any{"title": "changed"}, nil)
	if status != http.StatusBadRequest {
		t.Fatalf("missing version status = %d", status)
	}
}

func TestSyncPushIsIdempotent(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()
	status, body, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/tasks",
		map[string]any{"title": "同步任务"}, nil)
	if status != http.StatusCreated {
		t.Fatalf("create = %d %s", status, raw)
	}
	task := body["task"].(map[string]any)
	mutation := map[string]any{
		"mutationId": "mutation-0001", "entityType": "task", "entityId": task["id"],
		"op": "upsert", "baseVersion": task["version"],
		"entity": map[string]any{"id": task["id"], "title": "同步更新", "version": task["version"]},
	}
	push := map[string]any{"baseRevision": 1, "deviceId": "test-device", "mutations": []any{mutation}}
	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/sync/push", push, nil)
	if status != http.StatusOK {
		t.Fatalf("push = %d %s", status, raw)
	}
	firstRevision := body["revision"]
	retry := map[string]any{"baseRevision": 1, "deviceId": "test-device", "mutations": []any{mutation}}
	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/sync/push", retry, nil)
	if status != http.StatusOK {
		t.Fatalf("retry = %d %s", status, raw)
	}
	if len(body["duplicates"].([]any)) != 1 || body["revision"] != firstRevision {
		t.Fatalf("retry = %#v", body)
	}
}

func TestSyncTrashPurgeAndUndoKeepTheTombstone(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()
	status, body, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/tasks",
		map[string]any{"title": "回收站任务"}, nil)
	if status != http.StatusCreated {
		t.Fatalf("create = %d %s", status, raw)
	}
	task := body["task"].(map[string]any)
	push := func(mutationID, op string, baseVersion int, entity any) map[string]any {
		t.Helper()
		mutation := map[string]any{
			"mutationId": mutationID, "entityType": "task", "entityId": task["id"],
			"op": op, "baseVersion": baseVersion,
		}
		if entity != nil {
			mutation["entity"] = entity
		}
		status, pushed, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/sync/push",
			map[string]any{"deviceId": "test-device", "mutations": []any{mutation}}, nil)
		if status != http.StatusOK {
			t.Fatalf("%s = %d %s", op, status, raw)
		}
		return pushed["entities"].([]any)[0].(map[string]any)
	}

	deleted := push("trash-delete-0001", "delete", 1, nil)
	if deleted["deletedAt"] == nil || deleted["purgedAt"] != nil || deleted["version"] != float64(2) {
		t.Fatalf("delete = %#v", deleted)
	}
	purged := push("trash-purge-0001", "delete", 2, map[string]any{"purgedAt": "2026-11-30T09:00:00Z"})
	if purged["deletedAt"] == nil || purged["purgedAt"] != "2026-11-30T09:00:00Z" || purged["version"] != float64(3) {
		t.Fatalf("purge = %#v", purged)
	}
	restoredToTrash := push("trash-undo-0001", "delete", 3, map[string]any{"purgedAt": nil})
	if restoredToTrash["deletedAt"] == nil || restoredToTrash["purgedAt"] != nil || restoredToTrash["version"] != float64(4) {
		t.Fatalf("undo purge = %#v", restoredToTrash)
	}

	status, pulled, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/sync/pull",
		map[string]any{"sinceRevision": 0}, nil)
	if status != http.StatusOK {
		t.Fatalf("pull = %d %s", status, raw)
	}
	changes := pulled["changes"].([]any)
	last := changes[len(changes)-1].(map[string]any)["entity"].(map[string]any)
	if last["deletedAt"] == nil || last["purgedAt"] != nil {
		t.Fatalf("pull entity = %#v", last)
	}
}

func TestManualOrderSurvivesLegacySyncAndResetsOnMove(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()
	status, body, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/tasks",
		map[string]any{"title": "手动排序", "sortOrder": 1024}, nil)
	if status != http.StatusCreated {
		t.Fatalf("create = %d %s", status, raw)
	}
	task := body["task"].(map[string]any)
	for _, step := range []struct {
		name  string
		patch map[string]any
		want  int
	}{
		{"legacy-android", map[string]any{"title": "旧端更名", "projectId": "inbox", "sortOrder": 0}, 1024},
		{"legacy-harmony", map[string]any{"note": "旧端备注"}, 1024},
		{"explicit-clear", map[string]any{"sortOrder": 0, "sortOrderExplicit": true}, 0},
		{"new-order", map[string]any{"sortOrder": 2048}, 2048},
		{"move-without-order", map[string]any{"projectId": "work"}, 0},
		{"move-with-order", map[string]any{"projectId": "inbox", "sortOrder": 3072}, 3072},
	} {
		mutation := map[string]any{
			"mutationId": "order-" + step.name, "entityType": "task", "entityId": task["id"],
			"op": "upsert", "baseVersion": task["version"], "entity": step.patch,
		}
		status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/sync/push",
			map[string]any{"deviceId": "test-device", "mutations": []any{mutation}}, nil)
		if status != http.StatusOK {
			t.Fatalf("%s: push = %d %s", step.name, status, raw)
		}
		task = body["entities"].([]any)[0].(map[string]any)
		if task["sortOrder"] != float64(step.want) {
			t.Fatalf("%s: sortOrder = %v, want %d", step.name, task["sortOrder"], step.want)
		}
	}
	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/tasks/"+task["id"].(string)+"/move",
		map[string]any{"projectId": "work", "version": task["version"]}, nil)
	if status != http.StatusOK || body["task"].(map[string]any)["sortOrder"] != float64(0) {
		t.Fatalf("move = %d %s", status, raw)
	}
}

func TestSyncPushConflictEnvelopeAndDeviceSource(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()
	taskID := "task_sync_envelope_0001"

	createMutation := map[string]any{
		"mutationId": "mutation-sync-create-0001", "entityType": "task", "entityId": taskID,
		"op": "upsert", "baseVersion": 0,
		"entity": map[string]any{"id": taskID, "title": "设备来源任务"},
	}
	status, body, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/sync/push",
		map[string]any{
			"baseRevision": 0, "deviceId": "payload-device-a", "mutations": []any{createMutation},
		}, map[string]string{"X-Device-Id": "header-device-a"})
	if status != http.StatusOK {
		t.Fatalf("create push = %d %s", status, raw)
	}
	createdTask := body["entities"].([]any)[0].(map[string]any)
	if createdTask["updatedBy"] != "payload-device-a" {
		t.Fatalf("create updatedBy = %#v", createdTask["updatedBy"])
	}
	if createdTask["version"] != float64(1) {
		t.Fatalf("create version = %#v", createdTask["version"])
	}

	updateMutation := map[string]any{
		"mutationId": "mutation-sync-update-0001", "entityType": "task", "entityId": taskID,
		"op": "upsert", "baseVersion": 1,
		"entity": map[string]any{"id": taskID, "title": "设备 B 更新后的任务"},
	}
	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/sync/push",
		map[string]any{
			"baseRevision": body["revision"], "deviceId": "payload-device-b",
			"mutations": []any{updateMutation},
		}, map[string]string{"X-Device-Id": "header-device-b"})
	if status != http.StatusOK {
		t.Fatalf("update push = %d %s", status, raw)
	}
	updatedTask := body["entities"].([]any)[0].(map[string]any)
	revisionAfterUpdate := body["revision"]
	if updatedTask["updatedBy"] != "payload-device-b" || updatedTask["version"] != float64(2) {
		t.Fatalf("updated task = %#v", updatedTask)
	}

	staleMutation := map[string]any{
		"mutationId": "mutation-sync-stale-0001", "entityType": "task", "entityId": taskID,
		"op": "upsert", "baseVersion": 1,
		"entity": map[string]any{"id": taskID, "title": "不应覆盖的旧写入"},
	}
	stalePush := map[string]any{
		"baseRevision": revisionAfterUpdate, "deviceId": "payload-device-a",
		"mutations": []any{staleMutation},
	}
	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/sync/push",
		stalePush, map[string]string{"X-Device-Id": "header-device-a"})
	if status != http.StatusConflict {
		t.Fatalf("stale push = %d %s", status, raw)
	}
	errorEnvelope, ok := body["error"].(map[string]any)
	if !ok || errorEnvelope["code"] != "CONFLICT" {
		t.Fatalf("conflict error = %#v", body["error"])
	}
	if body["revision"] != revisionAfterUpdate {
		t.Fatalf("conflict revision = %#v, want %#v", body["revision"], revisionAfterUpdate)
	}
	conflicts, ok := body["conflicts"].([]any)
	if !ok || len(conflicts) != 1 {
		t.Fatalf("conflicts = %#v", body["conflicts"])
	}
	conflict := conflicts[0].(map[string]any)
	if conflict["mutationId"] != "mutation-sync-stale-0001" ||
		conflict["entityType"] != "task" || conflict["entityId"] != taskID {
		t.Fatalf("conflict identity = %#v", conflict)
	}
	serverEntity, ok := conflict["serverEntity"].(map[string]any)
	if !ok {
		t.Fatalf("serverEntity = %#v", conflict["serverEntity"])
	}
	if !reflect.DeepEqual(serverEntity, updatedTask) {
		t.Fatalf("serverEntity shape = %#v, want %#v", serverEntity, updatedTask)
	}

	status, body, raw = requestJSON(t, client, http.MethodGet, server.URL+"/v1/me", nil, nil)
	if status != http.StatusOK || body["revision"] != revisionAfterUpdate {
		t.Fatalf("revision after conflict = %d %s", status, raw)
	}
	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/sync/pull",
		map[string]any{"sinceRevision": revisionAfterUpdate, "deviceId": "payload-device-b"}, nil)
	if status != http.StatusOK || len(body["changes"].([]any)) != 0 {
		t.Fatalf("pull after conflict = %d %s", status, raw)
	}

	staleMutation["baseVersion"] = 2
	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/sync/push",
		stalePush, nil)
	if status != http.StatusOK || len(body["accepted"].([]any)) != 1 {
		t.Fatalf("retry after conflict = %d %s", status, raw)
	}
}

func TestSyncPushDeviceFallback(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()
	taskID := "task_sync_device_fallback_0001"
	status, body, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/sync/push",
		map[string]any{
			"baseRevision": 0,
			"mutations": []any{map[string]any{
				"mutationId": "mutation-sync-device-fallback-0001", "entityType": "task",
				"entityId": taskID, "op": "upsert", "baseVersion": 0,
				"entity": map[string]any{"id": taskID, "title": "无设备标识"},
			}},
		}, map[string]string{"X-Device-Id": ""})
	if status != http.StatusOK {
		t.Fatalf("fallback push = %d %s", status, raw)
	}
	task := body["entities"].([]any)[0].(map[string]any)
	if task["updatedBy"] != "unknown" {
		t.Fatalf("fallback updatedBy = %#v", task["updatedBy"])
	}
}

func TestFiltersAndAgent(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()
	status, _, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/filters/sync", map[string]any{
		"filters": []any{map[string]any{
			"id": "filter_demo", "name": "工作高优先级",
			"criteria":  map[string]any{"categoryId": "work", "priority": "high"},
			"updatedAt": 1_700_000_000_000, "version": 1, "deleted": false,
		}},
	}, nil)
	if status != http.StatusOK {
		t.Fatalf("filters = %d %s", status, raw)
	}
	status, body, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/agent/commands", map[string]any{
		"text": "明天下午3点开会 #工作 !高 提前30分钟", "timezone": "Asia/Shanghai",
	}, nil)
	if status != http.StatusOK {
		t.Fatalf("agent = %d %s", status, raw)
	}
	task := body["task"].(map[string]any)
	if task["title"] != "开会" || task["dueTime"] != "15:00" || task["priority"] != "high" ||
		task["reminderTimes"].([]any)[0] != "14:30" {
		t.Fatalf("agent task = %#v", task)
	}
}

func TestFilterSyncPreservesUpdatedAtAndTombstone(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()

	now := time.Now().UTC()
	createdAt := now.Add(-10 * time.Minute).UnixMilli()
	updatedAt := now.Add(-5 * time.Minute).UnixMilli()
	staleAt := now.Add(-8 * time.Minute).UnixMilli()
	deletedAt := now.Add(time.Minute).UnixMilli()
	filterPayload := func(name string, at, version int64, deleted bool) map[string]any {
		return map[string]any{
			"filters": []any{map[string]any{
				"id": "filter_contract_test", "name": name,
				"criteria":  map[string]any{"categoryId": "work"},
				"updatedAt": at, "version": version, "deleted": deleted,
			}},
		}
	}
	filterAt := func(body map[string]any) map[string]any {
		return body["filters"].([]any)[0].(map[string]any)
	}

	status, body, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/filters/sync",
		filterPayload("初始筛选", createdAt, 1, false), nil)
	if status != http.StatusOK {
		t.Fatalf("create filter = %d %s", status, raw)
	}
	if got := filterAt(body)["updatedAt"]; got != float64(createdAt) {
		t.Fatalf("created updatedAt = %v, want %d", got, createdAt)
	}

	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/filters/sync",
		filterPayload("更新筛选", updatedAt, 2, false), nil)
	if status != http.StatusOK {
		t.Fatalf("update filter = %d %s", status, raw)
	}
	updated := filterAt(body)
	if got := updated["updatedAt"]; got != float64(updatedAt) {
		t.Fatalf("updatedAt = %v, want %d", got, updatedAt)
	}
	if got := updated["version"]; got != float64(2) {
		t.Fatalf("version = %v, want 2", got)
	}

	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/filters/sync",
		filterPayload("更新筛选", updatedAt, 2, false), nil)
	if status != http.StatusOK {
		t.Fatalf("replay filter = %d %s", status, raw)
	}
	if got := filterAt(body); got["version"] != float64(2) || got["updatedAt"] != float64(updatedAt) {
		t.Fatalf("identical replay changed filter: %#v", got)
	}

	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/filters/sync",
		filterPayload("过期写入", staleAt, 99, false), nil)
	if status != http.StatusOK {
		t.Fatalf("stale update = %d %s", status, raw)
	}
	if got := filterAt(body); got["name"] != "更新筛选" || got["version"] != float64(2) {
		t.Fatalf("stale update changed filter: %#v", got)
	}

	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/filters/sync",
		filterPayload("更新筛选", deletedAt, 3, true), nil)
	if status != http.StatusOK {
		t.Fatalf("delete filter = %d %s", status, raw)
	}
	deleted := filterAt(body)
	if deleted["deleted"] != true || deleted["updatedAt"] != float64(deletedAt) ||
		deleted["version"] != float64(3) {
		t.Fatalf("deleted filter = %#v", deleted)
	}

	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/filters/sync",
		filterPayload("过期恢复", staleAt, 50, false), nil)
	if status != http.StatusOK {
		t.Fatalf("stale resurrect = %d %s", status, raw)
	}
	if got := filterAt(body); got["deleted"] != true || got["version"] != float64(3) {
		t.Fatalf("stale resurrect revived filter: %#v", got)
	}
}

func TestMetadataIdempotencyAndClientTagIDs(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()

	status, body, raw := requestJSON(t, client, http.MethodGet, server.URL+"/v1/metadata", nil, nil)
	if status != http.StatusOK {
		t.Fatalf("metadata = %d %s", status, raw)
	}
	projects := body["projects"].([]any)
	if len(projects) != 1 || projects[0].(map[string]any)["id"] != "inbox" {
		t.Fatalf("projects = %#v", projects)
	}
	if len(body["categories"].([]any)) != 3 {
		t.Fatalf("categories = %#v", body["categories"])
	}

	headers := map[string]string{"Idempotency-Key": "create-0001"}
	payload := map[string]any{
		"title": "只创建一次", "dueDate": "2026-11-16",
		"tagNames": []any{}, "tags": []any{map[string]any{
			"id": "tag_local_1", "name": "公司", "color": "#4772FA",
		}},
	}
	status, first, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/tasks", payload, headers)
	if status != http.StatusCreated {
		t.Fatalf("first create = %d %s", status, raw)
	}
	status, second, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/tasks", payload, headers)
	if status != http.StatusCreated {
		t.Fatalf("second create = %d %s", status, raw)
	}
	firstTask := first["task"].(map[string]any)
	secondTask := second["task"].(map[string]any)
	if firstTask["id"] != secondTask["id"] {
		t.Fatalf("idempotency mismatch: %v %v", firstTask["id"], secondTask["id"])
	}
	if firstTask["tagIds"].([]any)[0] != "tag_local_1" {
		t.Fatalf("client tag id lost: %#v", firstTask)
	}
	status, body, raw = requestJSON(t, client, http.MethodGet, server.URL+"/v1/tasks", nil, nil)
	if status != http.StatusOK || len(body["tasks"].([]any)) != 1 {
		t.Fatalf("tasks = %d %s", status, raw)
	}
}

func TestSyncPullReturnsIncrementalChanges(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()
	status, body, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/tasks",
		map[string]any{"title": "增量同步"}, nil)
	if status != http.StatusCreated {
		t.Fatalf("create = %d %s", status, raw)
	}
	taskID := body["task"].(map[string]any)["id"]
	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/sync/pull",
		map[string]any{"sinceRevision": 0, "deviceId": "test-device", "limit": 200}, nil)
	if status != http.StatusOK {
		t.Fatalf("pull = %d %s", status, raw)
	}
	changes := body["changes"].([]any)
	if len(changes) != 1 || changes[0].(map[string]any)["entityId"] != taskID {
		t.Fatalf("changes = %#v", changes)
	}
	revision := body["revision"].(float64)
	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/sync/pull",
		map[string]any{"sinceRevision": revision, "deviceId": "test-device"}, nil)
	if status != http.StatusOK || len(body["changes"].([]any)) != 0 {
		t.Fatalf("empty pull = %d %s", status, raw)
	}
}

func TestExternalICSSubscriptionAndRecurrence(t *testing.T) {
	icsServer := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "text/calendar")
		_, _ = fmt.Fprint(w, strings.ReplaceAll(`BEGIN:VCALENDAR
VERSION:2.0
X-WR-CALNAME:项目日历
BEGIN:VEVENT
UID:daily
DTSTAMP:20261101T000000Z
DTSTART;TZID=Asia/Shanghai:20261110T090000
DTEND;TZID=Asia/Shanghai:20261110T100000
RRULE:FREQ=DAILY;COUNT=5
SUMMARY:每日站会
LOCATION:会议室
END:VEVENT
BEGIN:VEVENT
UID:daily
DTSTAMP:20261101T000000Z
RECURRENCE-ID;TZID=Asia/Shanghai:20261112T090000
DTSTART;TZID=Asia/Shanghai:20261112T140000
DTEND;TZID=Asia/Shanghai:20261112T150000
SUMMARY:改期站会
END:VEVENT
BEGIN:VEVENT
UID:holiday
DTSTAMP:20261101T000000Z
DTSTART;VALUE=DATE:20261113
DTEND;VALUE=DATE:20261114
SUMMARY:全天活动
END:VEVENT
END:VCALENDAR
`, "\n", "\r\n"))
	}))
	defer icsServer.Close()

	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()
	emptyStatus, emptyBody, emptyRaw := requestJSON(t, client, http.MethodGet,
		server.URL+"/v1/external-events?from=2026-11-01&to=2026-11-02", nil, nil)
	empty, isArray := emptyBody["events"].([]any)
	if emptyStatus != http.StatusOK || !isArray || len(empty) != 0 {
		t.Fatalf("empty external window must be an array: %d %s", emptyStatus, emptyRaw)
	}
	status, body, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/external-calendars", map[string]any{
		"kind": "ics", "name": "测试订阅", "url": icsServer.URL, "color": "#336699",
	}, nil)
	if status != http.StatusCreated {
		t.Fatalf("create subscription = %d %s", status, raw)
	}
	subscription := body["subscription"].(map[string]any)
	if subscription["status"] != "ok" {
		t.Fatalf("subscription = %#v", subscription)
	}
	if subscription["url"] != icsServer.URL {
		t.Fatalf("subscription URL was not decrypted for the authenticated client: %#v", subscription)
	}
	status, body, raw = requestJSON(t, client, http.MethodGet,
		server.URL+"/v1/external-events?from=2026-11-10&to=2026-11-13", nil, nil)
	if status != http.StatusOK {
		t.Fatalf("events = %d %s", status, raw)
	}
	events := body["events"].([]any)
	if len(events) < 5 {
		t.Fatalf("events = %#v", events)
	}
	foundMoved := false
	foundAllDay := false
	for _, rawEvent := range events {
		event := rawEvent.(map[string]any)
		if event["title"] == "改期站会" && event["startTime"] == "14:00" {
			foundMoved = true
		}
		if event["title"] == "全天活动" && event["allDay"] == true {
			foundAllDay = true
		}
	}
	if !foundMoved || !foundAllDay {
		t.Fatalf("moved=%v allDay=%v events=%#v", foundMoved, foundAllDay, events)
	}
	subscriptionID := subscription["id"].(string)
	status, body, raw = requestJSON(t, client, http.MethodPatch,
		server.URL+"/v1/external-calendars/"+subscriptionID,
		map[string]any{"color": "#E26D68"}, nil)
	if status != http.StatusOK {
		t.Fatalf("patch subscription color = %d %s", status, raw)
	}
	if body["subscription"].(map[string]any)["color"] != "#E26D68" {
		t.Fatalf("patched subscription = %#v", body["subscription"])
	}
	status, body, raw = requestJSON(t, client, http.MethodGet,
		server.URL+"/v1/external-events?from=2026-11-10&to=2026-11-13", nil, nil)
	if status != http.StatusOK {
		t.Fatalf("events after color patch = %d %s", status, raw)
	}
	for _, rawEvent := range body["events"].([]any) {
		if rawEvent.(map[string]any)["calendarColor"] != "#E26D68" {
			t.Fatalf("calendar color was not updated: %#v", rawEvent)
		}
	}
	status, _, raw = requestJSON(t, client, http.MethodPost,
		server.URL+"/v1/external-calendars/"+subscriptionID+"/refresh", nil, nil)
	if status != http.StatusOK {
		t.Fatalf("refresh after color patch = %d %s", status, raw)
	}
	status, body, raw = requestJSON(t, client, http.MethodGet,
		server.URL+"/v1/external-events?from=2026-11-10&to=2026-11-13", nil, nil)
	if status != http.StatusOK {
		t.Fatalf("events after refresh = %d %s", status, raw)
	}
	for _, rawEvent := range body["events"].([]any) {
		if rawEvent.(map[string]any)["calendarColor"] != "#E26D68" {
			t.Fatalf("calendar color was overwritten by refresh: %#v", rawEvent)
		}
	}
}

func mustLocation(name string) *time.Location {
	loc, err := time.LoadLocation(name)
	if err != nil {
		panic(err)
	}
	return loc
}

func TestFilterSyncMutationReceipt(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	client := server.Client()
	at := time.Now().UTC().Add(-time.Minute).UnixMilli()
	payload := func(name string) map[string]any {
		return map[string]any{"filters": []any{map[string]any{
			"id": "filter_receipt_test", "mutationId": "filter-create-receipt",
			"name": name, "criteria": map[string]any{"categoryId": "work"},
			"updatedAt": at, "version": 1, "deleted": false,
		}}}
	}
	status, body, raw := requestJSON(t, client, http.MethodPost, server.URL+"/v1/filters/sync", payload("初始"), nil)
	if status != http.StatusOK {
		t.Fatalf("create filter = %d %s", status, raw)
	}
	if got := body["filters"].([]any)[0].(map[string]any)["version"]; got != float64(1) {
		t.Fatalf("created version = %v", got)
	}

	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/filters/sync", payload("初始"), nil)
	if status != http.StatusOK {
		t.Fatalf("replay filter = %d %s", status, raw)
	}
	if got := body["filters"].([]any)[0].(map[string]any)["version"]; got != float64(1) {
		t.Fatalf("replay changed version: %v", got)
	}

	status, body, raw = requestJSON(t, client, http.MethodPost, server.URL+"/v1/filters/sync", payload("换内容"), nil)
	if status != http.StatusConflict || body["error"].(map[string]any)["code"] != "MUTATION_REUSED" {
		t.Fatalf("reused mutation = %d %s", status, raw)
	}
}
