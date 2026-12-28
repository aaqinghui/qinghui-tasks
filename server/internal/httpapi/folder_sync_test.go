// Contract coverage for the workspace-scoped hierarchy and placement API.
// Includes legacy clients, idempotent receipts and schema upgrades.
// Tests use only generated data in a temporary SQLite database.
package httpapi

import (
	"path/filepath"
	"reflect"
	"testing"

	"github.com/qinghui/tasks-server/internal/store"
)

func TestProjectFolderSync(t *testing.T) {
	s, stop := newTestAPI(t)
	defer stop()
	legacy := planningCaller{t, s.Client(), s.URL, nil}
	a := planningCaller{t, s.Client(), s.URL, map[string]string{"X-Qinghui-Capabilities": "other, project-folder-sync"}}
	if !reflect.DeepEqual(a.call("GET", "/v1/metadata", nil, 200)["capabilities"], []any{"project-folder-sync", "habits-v1", "habit-journal-v1", "habit-preferences-v1"}) {
		t.Fatal("missing folder capability")
	}
	const kind = "projectFolder"
	root := map[string]any{"name": "工作", "sort": 4}
	legacy.put(kind, "folder", "root-legacy", 0, root, 400)
	created := a.put(kind, "folder", "root-create", 0, root, 200)
	if !reflect.DeepEqual(created, a.put(kind, "folder", "root-create", 0, root, 200)) {
		t.Fatal("receipt changed")
	}
	a.put(kind, "folder", "root-create", 0, map[string]any{"name": "other"}, 409)
	a.put(kind, "folder", "stale-root", 0, root, 409)
	a.put(kind, "child", "make-child", 0, map[string]any{"name": "child", "parentId": "folder"}, 200)
	a.put(kind, "folder", "root-cycle", 1, map[string]any{"name": "bad", "parentId": "child"}, 400)
	for _, v := range []map[string]any{{"name": ""}, {"name": "ok", "sort": -1}, {"name": "bad", "parentId": "missing"}, {"name": "bad", "icon": "12345678901234567"}} {
		a.put(kind, "invalid", "invalid-data", 0, v, 400)
	}
	project := projectCommand("proj-create", "read", 0)
	project["id"] = "reading"
	project["folderId"] = "folder"
	project["sort"] = 8
	first := a.call("POST", "/v1/projects", project, 201)
	renamed := obj(legacy.call("PATCH", "/v1/projects/reading", projectCommand("proj-rename", "book", 1), 200), "project")
	if renamed["folderId"] != "folder" || renamed["sort"] != float64(8) {
		t.Fatal(renamed)
	}
	del := map[string]any{"name": "工作", "deleted": true}
	removed := a.put(kind, "folder", "delete-root", 1, del, 200)
	if !reflect.DeepEqual(removed, a.put(kind, "folder", "delete-root", 1, del, 200)) {
		t.Fatal("cascade replay")
	}
	if !reflect.DeepEqual(first, a.call("POST", "/v1/projects", project, 201)) {
		t.Fatal("project replay changed")
	}
	m := a.call("GET", "/v1/metadata", nil, 200)
	if len(arr(m, "folders")) != 1 || arr(m, "folders")[0].(map[string]any)["parentId"] != nil {
		t.Fatal(m)
	}
	found := map[string]bool{}
	for _, raw := range arr(a.call("GET", "/v1/organizer/changes?since=0", nil, 200), "changes") {
		e := obj(raw.(map[string]any), "entity")
		d := obj(e, "data")
		if e["id"] == "child" && e["version"] == float64(2) && d["parentId"] == nil {
			found["child"] = true
		}
		if e["id"] == "reading" && e["version"] == float64(3) && d["folderId"] == nil {
			found["project"] = true
		}
	}
	if len(found) != 2 {
		t.Fatal(found)
	}
	for _, raw := range arr(legacy.call("GET", "/v1/organizer/changes", nil, 200), "changes") {
		if obj(raw.(map[string]any), "entity")["kind"] == kind {
			t.Fatal("leaked to legacy")
		}
	}
	move := projectCommand("move-project", "book", 3)
	move["folderId"] = "folder"
	a.call("PATCH", "/v1/projects/reading", move, 400)
	a.put(kind, "folder", "restore-root", 2, root, 200)
	a.call("PATCH", "/v1/projects/reading", move, 200)
	move = projectCommand("move-to-root", "book", 4)
	move["folderId"] = nil
	if obj(a.call("PATCH", "/v1/projects/reading", move, 200), "project")["folderId"] != nil {
		t.Fatal("explicit null ignored")
	}
}

// The v7 receipt has no placement columns. Replaying it after upgrade must
// return the original version and read placement without another write.
func TestFolderReceiptUpgrade(t *testing.T) {
	db, err := store.Open("sqlite://" + filepath.Join(t.TempDir(), "upgrade.db"))
	if err != nil {
		t.Fatal(err)
	}
	sqlDB, err := db.DB()
	if err != nil {
		t.Fatal(err)
	}
	defer sqlDB.Close()
	if err = store.Migrate(db); err != nil {
		t.Fatal(err)
	}
	for _, column := range []string{"folder_id", "sort_order", "metadata_stored"} {
		if err = db.Exec("ALTER TABLE project_write_receipts DROP COLUMN " + column).Error; err != nil {
			t.Fatal(err)
		}
	}
	if err = db.Create(&store.Workspace{ID: "ws", Revision: 4}).Error; err != nil {
		t.Fatal(err)
	}
	folder := "parent"
	if err = db.Create(&store.Project{WorkspaceID: "ws", ID: "p", Name: "new name", Version: 3, FolderID: &folder, SortOrder: 7}).Error; err != nil {
		t.Fatal(err)
	}
	key := "old-receipt"
	if err = db.Exec("INSERT INTO project_write_receipts(workspace_id, mutation_key, project_id, name, base_version, client_updated_at, version, modified_at, revision,created_at) VALUES (?,?,?,?,0,1,1,1,2,CURRENT_TIMESTAMP)", "ws", digestKey([]byte(key)), "p", "initial").Error; err != nil {
		t.Fatal(err)
	}
	for i := 0; i < 2; i++ {
		if err = store.Migrate(db); err != nil {
			t.Fatal(err)
		}
	}
	base := int64(0)
	got, err := applyProjectWrite(db, "ws", "actor", projectWriteRequest{ID: "p", Name: "initial", MutationID: key, BaseVersion: &base})
	if err != nil || got.Revision != 2 || got.Project.Version != 1 || got.Project.Name != "initial" || got.Project.Sort != 7 || !sameOptionalString(got.Project.FolderID, &folder) {
		t.Fatalf("replay = %+v %v", got, err)
	}
}
