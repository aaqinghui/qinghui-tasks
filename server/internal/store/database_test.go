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
