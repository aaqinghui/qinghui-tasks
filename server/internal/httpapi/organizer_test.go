package httpapi

import (
	"fmt"
	"net/http"
	"reflect"
	"testing"
)

type planningCaller struct {
	t       *testing.T
	client  *http.Client
	base    string
	headers map[string]string
}

func (p planningCaller) call(method, path string, input any, want int) map[string]any {
	p.t.Helper()
	status, reply, raw := requestJSON(p.t, p.client, method, p.base+path, input, p.headers)
	if status != want {
		p.t.Fatalf("%s %s = %d, want %d: %.1500s", method, path, status, want, raw)
	}
	return reply
}
func (p planningCaller) put(kind, id, key string, version int, data any, want int) map[string]any {
	p.t.Helper()
	return p.call("PUT", "/v1/organizer/"+kind+"/"+id, map[string]any{"mutationId": key, "baseVersion": version, "updatedAt": 1790000000000, "data": data}, want)
}
func arr(rows map[string]any, key string) []any         { return rows[key].([]any) }
func obj(row map[string]any, key string) map[string]any { return row[key].(map[string]any) }
func (p planningCaller) push(op, id, key string, baseVersion int, entity any, want int) map[string]any {
	p.t.Helper()
	return p.call("POST", "/v1/sync/push", map[string]any{"mutations": []any{map[string]any{"mutationId": key, "op": op, "entityId": id, "baseVersion": baseVersion, "entity": entity}}}, want)
}
func TestOrganizerAcrossSessionsAndLegacyClients(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	a := planningCaller{t, server.Client(), server.URL, nil}
	session := a.call("POST", "/v1/auth/login", map[string]any{"email": "test@example.com", "password": "secret123", "deviceName": "phone-b"}, 200)
	b := planningCaller{t, server.Client(), server.URL, map[string]string{"Authorization": "Bearer " + session["token"].(string)}}
	task := map[string]any{"id": "organizer-task", "title": "写方案", "deadlineDate": "2026-11-27", "dueDate": "2026-11-26"}
	a.call("POST", "/v1/tasks", task, 201)
	plan := map[string]any{"items": []any{map[string]string{"taskId": "organizer-task"}}}
	original := a.put("dayPlan", "2026-11-26", "choose-on-a", 0, plan, 200)
	if obj(original, "entity")["version"] != float64(1) {
		t.Fatalf("plan = %v", original)
	}
	empty := map[string]any{"items": []any{}}
	changed := b.put("dayPlan", "2026-11-26", "remove-on-b", 1, empty, 200)
	if obj(changed, "entity")["version"] != float64(2) {
		t.Fatal(changed)
	}
	if retry := b.put("dayPlan", "2026-11-26", "choose-on-a", 0, plan, 200); !reflect.DeepEqual(retry, original) {
		t.Fatalf("lost original receipt: %v", retry)
	}
	if duplicate := a.put("dayPlan", "2026-11-26", "new-key-no-change", 2, empty, 200); !reflect.DeepEqual(duplicate, changed) {
		t.Fatal("no-op modified revision")
	}
	if old := a.put("dayPlan", "2026-11-26", "stale-change", 1, plan, 409); !reflect.DeepEqual(old["entity"], changed["entity"]) {
		t.Fatal(old)
	}
	if reused := a.put("dayPlan", "2026-11-26", "choose-on-a", 0, empty, 409); obj(reused, "error")["code"] != "MUTATION_REUSED" {
		t.Fatal(reused)
	}
	a.put("dayPlan", "2026-02-30", "bad-day-key", 0, empty, 400)
	a.put("dayPlan", "2026-11-27", "invalid-ref", 0, map[string]any{"items": []any{map[string]string{"taskId": "foreign-or-missing"}}}, 404)
	a.put("dayPlan", "2026-11-27", "duplicate-ref", 0, map[string]any{"items": []any{map[string]string{"taskId": "organizer-task"}, map[string]string{"taskId": "organizer-task"}}}, 400)
	sample := map[string]any{"name": "出差准备", "items": []any{map[string]any{"key": "flight", "title": "订票", "startOffsetDays": -2, "deadlineOffsetDays": -1, "checklist": []string{"选座"}}, map[string]any{"key": "id", "parentKey": "flight", "title": "证件", "time": "10:00"}}}
	template := a.put("listTemplate", "trip", "save-trip-template", 0, sample, 200)
	a.put("listTemplate", "bad", "bad-template-tree", 0, map[string]any{"name": "坏引用", "items": []any{map[string]string{"key": "self", "parentKey": "self", "title": "循环"}}}, 400)
	first := b.call("GET", "/v1/organizer/changes?since=0&limit=1", nil, 200)
	if first["hasMore"] != true || !reflect.DeepEqual(arr(first, "changes")[0], original) {
		t.Fatal(first)
	}
	next := b.call("GET", fmt.Sprintf("/v1/organizer/changes?since=%.0f", first["nextCursor"]), nil, 200)
	changes := arr(next, "changes")
	if len(changes) != 2 || !reflect.DeepEqual(changes[0], changed) || !reflect.DeepEqual(changes[1], template) || next["hasMore"] != false {
		t.Fatal(next)
	}
	legacy := a.call("POST", "/v1/sync/pull", map[string]int{"sinceRevision": 0}, 200)
	if len(arr(legacy, "changes")) != 1 || arr(legacy, "changes")[0].(map[string]any)["entityType"] != "task" {
		t.Fatal(legacy)
	}
}

func TestOrganizerTagsPreserveRelationsAndWorkspaceIsolation(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	a := planningCaller{t, server.Client(), server.URL, nil}
	register := a.call("POST", "/v1/auth/register", map[string]string{"email": "organizer-b@example.test", "password": "synthetic-beta-password"}, 201)
	b := planningCaller{t, server.Client(), server.URL, map[string]string{"Authorization": "Bearer " + register["token"].(string)}}
	anonymous := planningCaller{t, server.Client(), server.URL, map[string]string{"Authorization": ""}}
	anonymous.call("GET", "/v1/organizer/changes", nil, 401)
	b.put("tag", "cost", "foreign-edit", 1, map[string]string{"projectId": "inbox", "name": "报销"}, 404)
	mine := a.put("tag", "cost", "make-same-id", 0, map[string]string{"projectId": "inbox", "name": "发票", "color": "#123456"}, 200)
	other := b.put("tag", "cost", "make-same-id", 0, map[string]string{"projectId": "inbox", "name": "账单"}, 200)
	if reflect.DeepEqual(mine, other) {
		t.Fatal("workspaces shared a tag")
	}
	saved := a.call("POST", "/v1/tasks", map[string]any{"id": "cost-task", "title": "交发票", "tagIds": []string{"cost"}}, 201)
	if !reflect.DeepEqual(arr(obj(saved, "task"), "tagIds"), []any{"cost"}) {
		t.Fatal(saved)
	}
	rename := a.put("tag", "cost", "rename-tag-a", 1, map[string]string{"projectId": "inbox", "name": "报销"}, 200)
	data := obj(obj(rename, "entity"), "data")
	if data["color"] != "#123456" || data["name"] != "报销" {
		t.Fatal(rename)
	}
	staleClient := map[string]any{"version": 1, "title": "交差旅发票", "tags": []any{map[string]string{"id": "cost", "name": "发票"}}, "tagIds": []string{"cost"}, "tagNames": []string{"发票"}}
	saved = a.call("PATCH", "/v1/tasks/cost-task", staleClient, 200)
	if !reflect.DeepEqual(arr(obj(saved, "task"), "tagNames"), []any{"报销"}) {
		t.Fatalf("stale label recreated: %v", saved)
	}
	meta := a.call("GET", "/v1/metadata", nil, 200)
	for _, v := range arr(meta, "projects") {
		project := v.(map[string]any)
		if project["id"] == "inbox" {
			tags := arr(project, "tags")
			if len(tags) != 1 || tags[0].(map[string]any)["version"] != float64(2) {
				t.Fatal(tags)
			}
		}
	}
	theirs := b.call("GET", "/v1/organizer/changes", nil, 200)
	if len(arr(theirs, "changes")) != 1 || !reflect.DeepEqual(arr(theirs, "changes")[0], other) {
		t.Fatal(theirs)
	}
	b.put("dayPlan", "2026-11-26", "foreign-task-ref", 0, map[string]any{"items": []any{map[string]string{"taskId": "cost-task"}}}, 404)
}

func TestOrganizerTagTombstone(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	a := planningCaller{t, server.Client(), server.URL, nil}
	b := planningCaller{t, server.Client(), server.URL, map[string]string{}}
	login := a.call("POST", "/v1/auth/login", map[string]any{"email": "test@example.com", "password": "secret123", "deviceName": "tag-tombstone"}, 200)
	b = planningCaller{t, server.Client(), server.URL, map[string]string{"Authorization": "Bearer " + login["token"].(string)}}

	tag := map[string]any{"projectId": "inbox", "name": "发票", "color": "#123456"}
	created := a.put("tag", "tombstone-tag", "tag-create", 0, tag, 200)
	if obj(obj(created, "entity"), "data")["deleted"] != nil {
		t.Fatalf("active tag unexpectedly has deleted state: %v", created)
	}
	tag["deleted"] = true
	task := a.call("POST", "/v1/tasks", map[string]any{
		"id": "tagged-task", "title": "带标签任务", "tagIds": []string{"tombstone-tag"},
	}, 201)
	if !reflect.DeepEqual(arr(obj(task, "task"), "tagIds"), []any{"tombstone-tag"}) {
		t.Fatalf("task tag before delete = %v", task)
	}
	deleted := b.put("tag", "tombstone-tag", "tag-delete", 1, tag, 200)
	data := obj(obj(deleted, "entity"), "data")
	if data["deleted"] != true || obj(deleted, "entity")["version"] != float64(2) {
		t.Fatalf("tag tombstone = %v", deleted)
	}

	for _, value := range a.call("GET", "/v1/metadata", nil, 200)["projects"].([]any) {
		project := value.(map[string]any)
		if project["id"] != "inbox" {
			continue
		}
		for _, tagValue := range project["tags"].([]any) {
			if tagValue.(map[string]any)["id"] == "tombstone-tag" {
				t.Fatal("deleted tag remained in metadata")
			}
		}
	}
	changes := a.call("GET", "/v1/organizer/changes?since=0&limit=20", nil, 200)["changes"].([]any)
	found := false
	for _, value := range changes {
		entity := value.(map[string]any)["entity"].(map[string]any)
		if entity["kind"] == "tag" && entity["id"] == "tombstone-tag" {
			found = entity["data"].(map[string]any)["deleted"] == true
		}
	}
	if !found {
		t.Fatalf("tag tombstone missing from organizer changes: %v", changes)
	}
	read := a.call("GET", "/v1/tasks/tagged-task", nil, 200)
	if len(arr(obj(read, "task"), "tagIds")) != 0 {
		t.Fatalf("deleted tag remained on task: %v", read)
	}
}

func TestPlanningDeadlineAndExplicitRestore(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	c := planningCaller{t, server.Client(), server.URL, nil}
	date := "2026-11-27"
	repeat := map[string]any{"type": "daily", "instances": map[string]any{"2026-11-26": map[string]any{"deadlineDate": date, "note": "实例"}}}
	c.call("POST", "/v1/tasks", map[string]any{"id": "deadline-task", "title": "草稿", "deadlineDate": date, "dueDate": "2026-11-24", "repeat": repeat,
		"checklistItems": []any{map[string]string{"id": "proof", "title": "校对"}}, "reminderTimes": []string{"09:00"}}, 201)
	c.call("PATCH", "/v1/tasks/deadline-task", map[string]any{"version": 1, "deadlineDate": "bad"}, 400)
	c.call("PATCH", "/v1/tasks/deadline-task", map[string]any{"version": 1, "repeat": map[string]any{"instances": map[string]any{"2026-11-26": map[string]string{"deadlineDate": "2026-02-30"}}}}, 400)
	legacy := c.call("PATCH", "/v1/tasks/deadline-task", map[string]any{"version": 1, "dueDate": "2026-11-25", "repeat": map[string]string{"type": "daily"}}, 200)
	task := obj(legacy, "task")
	inst := obj(obj(obj(task, "repeat"), "instances"), "2026-11-26")
	if task["deadlineDate"] != date || inst["deadlineDate"] != date {
		t.Fatal(task)
	}
	done := c.call("PATCH", "/v1/tasks/deadline-task", map[string]any{"version": 2, "completed": true, "completedAt": "2026-11-22T12:00:00Z", "deadlineDate": nil}, 200)
	if obj(done, "task")["deadlineDate"] != nil || obj(done, "task")["completedAt"] != "2026-11-22T12:00:00Z" {
		t.Fatal(done)
	}
	c.push("delete", "deadline-task", "delete-a-task", 3, nil, 200)
	c.push("upsert", "deadline-task", "old-offline-edit", 0, map[string]string{"title": "过时的副本"}, 409)
	c.push("restore", "deadline-task", "stale-restore", 2, nil, 409)
	c.push("restore", "deadline-task", "bad-destination", 4, map[string]string{"projectId": "missing-project"}, 404)
	c.call("POST", "/v1/projects", map[string]any{"id": "work", "name": "工作清单", "mutationId": "make-restore-destination", "baseVersion": 0, "updatedAt": 1790000000000}, 201)
	restored := c.push("restore", "deadline-task", "restore-from-bin", 4, map[string]string{"projectId": "work"}, 200)
	row := arr(restored, "entities")[0].(map[string]any)
	if row["deletedAt"] != nil || row["projectId"] != "work" || row["title"] != "草稿" || len(arr(row, "checklistItems")) != 1 || !reflect.DeepEqual(arr(row, "reminderTimes"), []any{"09:00"}) {
		t.Fatal(row)
	}
	replay := c.push("restore", "deadline-task", "restore-from-bin", 4, map[string]string{"projectId": "work"}, 200)
	if replay["revision"] != restored["revision"] || len(arr(replay, "duplicates")) != 1 {
		t.Fatal(replay)
	}
	reused := c.push("restore", "deadline-task", "restore-from-bin", 4, map[string]string{"projectId": "inbox"}, 409)
	if obj(reused, "error")["code"] != "MUTATION_REUSED" {
		t.Fatal(reused)
	}
}

func TestProjectBoardAcrossMetadataAndOrganizer(t *testing.T) {
	server, cleanup := newTestAPI(t)
	defer cleanup()
	c := planningCaller{t, server.Client(), server.URL, nil}
	c.call("POST", "/v1/projects", map[string]any{"id": "trips", "name": "差旅", "mutationId": "create-trips", "baseVersion": 0, "updatedAt": 1790000000000}, 201)
	waiting := map[string]any{"id": "waiting", "name": "等回复", "sort": 20, "projectId": "trips", "icon": "🕒"}
	preparing := map[string]any{"id": "ready", "name": "待出发", "sort": 10, "color": "#123456"}
	data := map[string]any{"columns": []any{waiting, preparing}}
	c.put("boardColumns", "missing", "hidden-board", 0, map[string]any{"columns": []any{}}, 404)
	c.put("boardColumns", "trips", "bad-column", 0, map[string]any{"columns": []any{waiting, waiting}}, 400)
	layout := c.put("boardColumns", "trips", "layout-prepare", 0, data, 200)
	got := arr(obj(obj(layout, "entity"), "data"), "columns")
	if len(got) != 2 || got[0].(map[string]any)["id"] != "ready" || got[1].(map[string]any)["name"] != "等回复" {
		t.Fatal(got)
	}
	changes := c.call("GET", "/v1/organizer/changes?since=1", nil, 200)
	if list := arr(changes, "changes"); len(list) != 1 || !reflect.DeepEqual(list[0], layout) {
		t.Fatal(changes)
	}
	read := func() ([]string, int) {
		meta := c.call("GET", "/v1/metadata", nil, 200)
		var ids []string
		inbox := 0
		for _, item := range arr(meta, "kanbanStatuses") {
			column := item.(map[string]any)
			if column["projectId"] == "trips" {
				ids = append(ids, column["id"].(string))
			} else if column["projectId"] == "inbox" {
				inbox++
			}
		}
		return ids, inbox
	}
	if ids, inbox := read(); inbox != 5 || !reflect.DeepEqual(ids, []string{"ready", "waiting"}) {
		t.Fatalf("board metadata: %v, inbox: %d", ids, inbox)
	}
	c.put("boardColumns", "trips", "reset-board", 1, map[string]any{"columns": []any{}}, 200)
	if ids, inbox := read(); len(ids) != 0 || inbox != 5 {
		t.Fatalf("reset board: %v, inbox: %d", ids, inbox)
	}
}

func TestCategoryRoundTripAcrossDevices(t *testing.T) {
	s, done := newTestAPI(t)
	defer done()
	android := planningCaller{t, s.Client(), s.URL, nil}
	login := android.call("POST", "/v1/auth/login", map[string]string{"email": "test@example.com", "password": "secret123", "deviceName": "test-harmony"}, 200)
	harmony := planningCaller{t, s.Client(), s.URL, map[string]string{"Authorization": "Bearer " + login["token"].(string)}}
	data := map[string]any{"name": "合成分类", "color": "#4477AA", "icon": "📖", "deleted": false}
	id := "synthetic-category"
	write := android.put("category", id, "category-create-android", 0, data, 200)
	if retry := android.put("category", id, "category-create-android", 0, data, 200); !reflect.DeepEqual(write, retry) {
		t.Fatal("retry changed receipt")
	}
	metadata := harmony.call("GET", "/v1/metadata", nil, 200)
	has := func(rows []any, id string) bool {
		for _, r := range rows {
			if r.(map[string]any)["id"] == id {
				return true
			}
		}
		return false
	}
	if metadata["categoryWrites"] != true || !has(arr(metadata, "categories"), id) {
		t.Fatal("new category absent on second device")
	}
	data["name"] = "鸿蒙改名"
	harmony.put("category", id, "category-rename-harmony", 1, data, 200)
	android.put("category", id, "category-stale-write", 1, data, 409)
	other := android.call("POST", "/v1/auth/register", map[string]string{"email": "category-b@example.test", "password": "synthetic-beta-password"}, 201)
	isolated := planningCaller{t, s.Client(), s.URL, map[string]string{"Authorization": "Bearer " + other["token"].(string)}}
	if has(arr(isolated.call("GET", "/v1/metadata", nil, 200), "categories"), id) {
		t.Fatal("workspace leak")
	}
	isolated.put("category", id, "unknown-category-other", 2, data, 404)
	data["deleted"] = true
	harmony.put("category", id, "category-delete-on-b", 2, data, 200)
	metadata = android.call("GET", "/v1/metadata", nil, 200)
	if has(arr(metadata, "categories"), id) || !has(arr(metadata, "categoryTombstones"), id) {
		t.Fatal("deletion failed to propagate")
	}
}
