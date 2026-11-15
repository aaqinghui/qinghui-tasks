package httpapi

import (
	"bytes"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/qinghui/tasks-server/internal/config"
	"github.com/qinghui/tasks-server/internal/external"
	"github.com/qinghui/tasks-server/internal/secure"
	"github.com/qinghui/tasks-server/internal/store"
)

type testAPI struct {
	server *httptest.Server
	db     *storeDB
}

type storeDB = storeTestDB

type storeTestDB struct{}

func newTestAPI(t *testing.T) (*httptest.Server, func()) {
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
		DatabaseURL: "sqlite://" + path, APIToken: "secret", WorkspaceID: "ws_default",
		Timezone: mustLocation("Asia/Shanghai"), TimezoneName: "Asia/Shanghai",
		SecretMaterial: "test-secret", ExternalSyncEvery: time.Hour, ExternalSyncOnBoot: false,
	}
	manager := &external.Manager{DB: db, Box: secure.New(cfg.SecretMaterial), Timezone: cfg.TimezoneName}
	if err := EnsureWorkspace(db, cfg, manager); err != nil {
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
	return server, cleanup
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
	request.Header.Set("Authorization", "Bearer secret")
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
}

func mustLocation(name string) *time.Location {
	loc, err := time.LoadLocation(name)
	if err != nil {
		panic(err)
	}
	return loc
}
