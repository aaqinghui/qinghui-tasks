package store

import (
	"path/filepath"
	"strings"
	"testing"
)

func TestClockStringValueUsesMySQLCompatibleTime(t *testing.T) {
	value, err := ClockString("21:30").Value()
	if err != nil {
		t.Fatal(err)
	}
	if value != "21:30" {
		t.Fatalf("clock value = %#v", value)
	}
	var clock ClockString
	if err := clock.Scan([]byte("21:30:00")); err != nil {
		t.Fatal(err)
	}
	if clock != "21:30" {
		t.Fatalf("scanned clock = %#v", clock)
	}
}

func TestMySQLDSNParsesURLAndForcesUTC(t *testing.T) {
	dsn, err := mysqlDSN("mysql://qinghui:secret@db:3306/qinghui?charset=utf8mb4")
	if err != nil {
		t.Fatal(err)
	}
	for _, expected := range []string{
		"qinghui:secret@tcp(db:3306)/qinghui",
		"parseTime=true",
		"loc=UTC",
		"charset=utf8mb4",
	} {
		if !strings.Contains(dsn, expected) {
			t.Fatalf("DSN %q does not contain %q", dsn, expected)
		}
	}
}

func TestMySQLDSNRejectsInvalidURL(t *testing.T) {
	if _, err := mysqlDSN("mysql://missing-host"); err == nil {
		t.Fatal("expected invalid URL to be rejected")
	}
}

func TestProjectReceiptsUpgradeFromV4(t *testing.T) {
	db, err := Open("sqlite://" + filepath.Join(t.TempDir(), "v4.db"))
	if err != nil {
		t.Fatal(err)
	}
	sqlDB, err := db.DB()
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = sqlDB.Close() })
	if err := db.AutoMigrate(&Project{}, &SchemaMigration{}); err != nil {
		t.Fatal(err)
	}
	if err := db.Create(&SchemaMigration{Version: 4, AppliedAt: "2026-11-16T00:00:00Z"}).Error; err != nil {
		t.Fatal(err)
	}
	old := Project{ID: "old-list", WorkspaceID: "space", Name: "旧清单", Version: 7, SortOrder: 2048}
	if err := db.Create(&old).Error; err != nil {
		t.Fatal(err)
	}
	if err := Migrate(db); err != nil {
		t.Fatal(err)
	}
	receipt := ProjectWriteReceipt{
		WorkspaceID: "space", MutationKey: "one", ProjectID: old.ID, Name: old.Name, Version: old.Version,
	}
	if err := db.Create(&receipt).Error; err != nil {
		t.Fatal(err)
	}
	if err := Migrate(db); err != nil {
		t.Fatal(err)
	}
	var row Project
	if err := db.Take(&row, "workspace_id = ? AND id = ?", old.WorkspaceID, old.ID).Error; err != nil {
		t.Fatal(err)
	}
	if row.Name != old.Name || row.Version != old.Version || row.SortOrder != old.SortOrder {
		t.Fatalf("v4 project changed: %+v", row)
	}
	var kept ProjectWriteReceipt
	if err := db.Take(&kept, "workspace_id = ? AND mutation_key = ?", receipt.WorkspaceID, receipt.MutationKey).Error; err != nil || kept.Version != receipt.Version {
		t.Fatalf("receipt after restart = %+v, error = %v", kept, err)
	}
	var versions int64
	if err := db.Model(&SchemaMigration{}).Where("version IN ?", []int{4, 5}).Count(&versions).Error; err != nil || versions != 2 {
		t.Fatalf("migration count = %d, error = %v", versions, err)
	}
}

func TestPlanningMigrationKeepsLegacyTasksAndTagLinks(t *testing.T) {
	db, err := Open("sqlite://" + filepath.Join(t.TempDir(), "planning-v5.db"))
	if err != nil {
		t.Fatal(err)
	}
	sqlDB, err := db.DB()
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = sqlDB.Close() })
	if err := Migrate(db); err != nil {
		t.Fatal(err)
	}
	// Reconstruct the affected v5 tables with their original keys, indexes and associations.
	for _, statement := range []string{
		"DROP INDEX ux_tag_workspace_public", "ALTER TABLE tags DROP COLUMN public_id",
		"ALTER TABLE tasks DROP COLUMN deadline_date",
		"ALTER TABLE mutation_receipts DROP COLUMN entity_id", "ALTER TABLE mutation_receipts DROP COLUMN operation",
		"ALTER TABLE mutation_receipts DROP COLUMN restore_intent",
		"DROP TABLE organizer_documents", "DROP TABLE organizer_receipts",
		"DELETE FROM schema_migrations WHERE version = 6",
	} {
		if err := db.Exec(statement).Error; err != nil {
			t.Fatal(err)
		}
	}
	for _, statement := range []string{
		"INSERT INTO tags(id, workspace_id, project_id, name, created_at, updated_at) VALUES ('v5-tag', 'space', 'inbox', '旧标签', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)",
		"INSERT INTO tasks(id, workspace_id, project_id, title, note, all_day, created_at, updated_at, version) VALUES ('v5-task', 'space', 'inbox', '旧任务', '仍要保留', 1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP, 7)",
		"INSERT INTO task_tags(task_id, tag_id) VALUES ('v5-task', 'v5-tag')",
		"INSERT INTO mutation_receipts(mutation_id, workspace_id, device_id, revision, created_at) VALUES ('old-key', 'space', 'phone', 11, CURRENT_TIMESTAMP)",
	} {
		if err := db.Exec(statement).Error; err != nil {
			t.Fatal(err)
		}
	}
	for i := 0; i < 2; i++ {
		if err := Migrate(db); err != nil {
			t.Fatal(err)
		}
	}
	var task Task
	if err := db.Preload("Tags").Take(&task, "id = ?", "v5-task").Error; err != nil {
		t.Fatal(err)
	}
	if task.Version != 7 || task.DeadlineDate != nil || task.Note != "仍要保留" ||
		len(task.Tags) != 1 || task.Tags[0].ID != "v5-tag" || task.Tags[0].PublicID != nil || task.Tags[0].Name != "旧标签" {
		t.Fatalf("migrated task: %+v, tags: %+v", task, task.Tags)
	}
	var receipt MutationReceipt
	if err := db.Take(&receipt, "mutation_id = ?", "old-key").Error; err != nil || receipt.Revision != 11 || receipt.Operation != "" {
		t.Fatalf("migrated receipt: %+v, error: %v", receipt, err)
	}
}

func TestMigrateUpgradesSingleColumnMetadataPrimaryKeys(t *testing.T) {
	path := filepath.Join(t.TempDir(), "legacy.db")
	db, err := Open("sqlite://" + path)
	if err != nil {
		t.Fatal(err)
	}
	defer func() {
		sqlDB, _ := db.DB()
		if sqlDB != nil {
			_ = sqlDB.Close()
		}
	}()
	legacySchemas := map[string]string{
		"project_folders": "icon TEXT NOT NULL DEFAULT '', sort_order INTEGER NOT NULL DEFAULT 0, collapsed INTEGER NOT NULL DEFAULT 0, version INTEGER NOT NULL DEFAULT 1",
		"projects":        "color TEXT NOT NULL DEFAULT '#4772FA', icon TEXT NOT NULL DEFAULT '', sort_order INTEGER NOT NULL DEFAULT 0, archived INTEGER NOT NULL DEFAULT 0, version INTEGER NOT NULL DEFAULT 1",
		"categories":      "color TEXT NOT NULL DEFAULT '#4772FA', icon TEXT NOT NULL DEFAULT '', sort_order INTEGER NOT NULL DEFAULT 0, version INTEGER NOT NULL DEFAULT 1",
		"kanban_columns":  "project_id TEXT NOT NULL DEFAULT 'inbox', color TEXT NOT NULL DEFAULT '#4772FA', icon TEXT NOT NULL DEFAULT '', is_fixed INTEGER NOT NULL DEFAULT 0, sort_order INTEGER NOT NULL DEFAULT 0, version INTEGER NOT NULL DEFAULT 1",
	}
	for table, extra := range legacySchemas {
		statement := "CREATE TABLE " + table +
			" (id TEXT PRIMARY KEY NOT NULL, workspace_id TEXT NOT NULL, name TEXT NOT NULL, " +
			extra + ", created_at DATETIME NOT NULL, updated_at DATETIME NOT NULL, deleted_at DATETIME)"
		if err := db.Exec(statement).Error; err != nil {
			t.Fatal(err)
		}
		for _, index := range []string{"workspace_id", "deleted_at"} {
			if err := db.Exec(
				"CREATE INDEX " + quoteIdentifier("idx_"+table+"_"+index) +
					" ON " + quoteIdentifier(table) + " (" + quoteIdentifier(index) + ")",
			).Error; err != nil {
				t.Fatal(err)
			}
		}
		if err := db.Exec(
			"INSERT INTO "+table+" (id, workspace_id, name, created_at, updated_at) VALUES (?, ?, ?, ?, ?)",
			table+"_legacy", "ws_default", "legacy", "2025-01-01T00:00:00Z", "2025-01-01T00:00:00Z",
		).Error; err != nil {
			t.Fatal(err)
		}
	}
	if err := Migrate(db); err != nil {
		t.Fatal(err)
	}
	if err := Migrate(db); err != nil {
		t.Fatalf("second migration must be idempotent: %v", err)
	}
	var version int64
	if err := db.Model(&SchemaMigration{}).Where("version = ?", 7).Count(&version).Error; err != nil {
		t.Fatal(err)
	}
	if version != 1 {
		t.Fatalf("schema migration v7 count = %d", version)
	}
	for _, model := range []any{&AdminSession{}, &AuditEvent{}, &DeviceAuthRequest{}} {
		if !db.Migrator().HasTable(model) {
			t.Fatalf("missing admin schema table %T", model)
		}
	}
	if !db.Migrator().HasColumn(&User{}, "instance_role") {
		t.Fatal("users.instance_role was not migrated")
	}
	for _, table := range []string{"project_folders", "projects", "categories", "kanban_columns"} {
		var columns []struct {
			Name string `gorm:"column:name"`
			PK   int    `gorm:"column:pk"`
		}
		if err := db.Raw("PRAGMA table_info(`" + table + "`)").Scan(&columns).Error; err != nil {
			t.Fatal(err)
		}
		primaryKeys := 0
		for _, column := range columns {
			if column.PK > 0 {
				primaryKeys++
			}
		}
		if primaryKeys != 2 {
			t.Fatalf("%s primary key columns = %d, want 2", table, primaryKeys)
		}
		var count int64
		if err := db.Table(table).Where("id = ?", table+"_legacy").Count(&count).Error; err != nil {
			t.Fatal(err)
		}
		if count != 1 {
			t.Fatalf("%s migrated row count = %d", table, count)
		}
	}
}
