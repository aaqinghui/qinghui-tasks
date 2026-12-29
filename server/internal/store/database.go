package store

import (
	"fmt"
	"log"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/glebarez/sqlite"
	"gorm.io/driver/mysql"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

// Open accepts the documented QINGHUI_DATABASE_URL forms: sqlite://, file: and
// mysql:// (or mysql+pymysql://). sqlite:// files get foreign keys and a busy
// timeout; MySQL DSNs are normalized to UTC and utf8mb4.
func Open(databaseURL string) (*gorm.DB, error) {
	gormConfig := &gorm.Config{
		Logger: logger.Default.LogMode(logger.Silent),
	}
	var dialector gorm.Dialector
	switch {
	case strings.HasPrefix(databaseURL, "sqlite://"):
		path := strings.TrimPrefix(databaseURL, "sqlite://")
		if strings.HasPrefix(path, "/./") {
			path = strings.TrimPrefix(path, "/")
		}
		if path == "" || path == ":memory:" || path == "/:memory:" {
			dialector = sqlite.Open("file::memory:?cache=shared")
		} else {
			if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
				return nil, err
			}
			dialector = sqlite.Open(path + "?_pragma=foreign_keys(1)&_pragma=busy_timeout(5000)")
		}
	case strings.HasPrefix(databaseURL, "mysql://"), strings.HasPrefix(databaseURL, "mysql+pymysql://"):
		dsn, err := mysqlDSN(databaseURL)
		if err != nil {
			return nil, err
		}
		dialector = mysql.Open(dsn)
	case strings.HasPrefix(databaseURL, "file:"):
		dialector = sqlite.Open(databaseURL)
	default:
		return nil, fmt.Errorf("unsupported QINGHUI_DATABASE_URL %q", databaseURL)
	}
	db, err := gorm.Open(dialector, gormConfig)
	if err != nil {
		return nil, err
	}
	sqlDB, err := db.DB()
	if err != nil {
		return nil, err
	}
	sqlDB.SetMaxOpenConns(20)
	sqlDB.SetMaxIdleConns(5)
	sqlDB.SetConnMaxLifetime(time.Hour)
	return db, nil
}

func mysqlDSN(raw string) (string, error) {
	normalized := strings.Replace(raw, "mysql+pymysql://", "mysql://", 1)
	parsed, err := url.Parse(normalized)
	if err != nil {
		return "", err
	}
	if parsed.User == nil || parsed.Host == "" {
		return "", fmt.Errorf("invalid mysql URL")
	}
	password, _ := parsed.User.Password()
	host := parsed.Host
	if !strings.Contains(host, ":") {
		host += ":3306"
	}
	query := parsed.Query()
	query.Set("parseTime", "true")
	query.Set("loc", "UTC")
	query.Set("charset", "utf8mb4")
	return fmt.Sprintf(
		"%s:%s@tcp(%s)%s?%s",
		parsed.User.Username(), password, host, parsed.Path, query.Encode(),
	), nil
}

// Migrate is re-runnable: it upgrades legacy single-column primary keys first,
// then AutoMigrate adds missing tables and columns, then schema version rows
// record that the migration has run.
func Migrate(db *gorm.DB) error {
	if err := migrateCompositePrimaryKeys(db); err != nil {
		return err
	}
	if err := db.AutoMigrate(
		&User{}, &Workspace{}, &WorkspaceMember{}, &AuthSession{}, &SyncInstance{},
		&HabitGroup{}, &HabitState{}, &ProfileChange{}, &NavigationHead{}, &PersonalMatrix{}, &MatrixReceipt{},
		&AdminSession{}, &AuditEvent{}, &DeviceAuthRequest{},
		&ProjectFolder{}, &Project{}, &Category{}, &SavedFilter{},
		&KanbanColumn{}, &Tag{}, &Task{}, &ChecklistItem{}, &Reminder{},
		&SyncChange{}, &TaskHistoryRow{}, &HistoryPolicy{}, &HistorySegment{}, &MutationReceipt{}, &FilterSyncReceipt{}, &ProjectWriteReceipt{}, &OrganizerDocument{}, &OrganizerReceipt{}, &SchemaMigration{},
		&ExternalSubscription{}, &ExternalCalendar{}, &ExternalEvent{}, &FileCalendar{}, &FileCalendarReceipt{},
	); err != nil {
		return err
	}
	if err := provisionSyncInstance(db); err != nil {
		return err
	}
	for _, migration := range []SchemaMigration{
		// Keep rows for older schema versions so repeated startup stays idempotent;
		// version 7 adds the instance-admin sessions, audit and device-auth schema.
		{Version: 4, AppliedAt: "2026-11-16T00:00:00Z"},
		{Version: 5, AppliedAt: time.Now().UTC().Format(time.RFC3339)},
		{Version: 6, AppliedAt: time.Now().UTC().Format(time.RFC3339)},
		{Version: 7, AppliedAt: time.Now().UTC().Format(time.RFC3339)},
		{Version: 8, AppliedAt: time.Now().UTC().Format(time.RFC3339)},
		{Version: 9, AppliedAt: time.Now().UTC().Format(time.RFC3339)},
		{Version: 10, AppliedAt: time.Now().UTC().Format(time.RFC3339)},
	} {
		if err := db.FirstOrCreate(&migration, SchemaMigration{Version: migration.Version}).Error; err != nil {
			return err
		}
	}
	log.Printf("database schema ready")
	return nil
}

func migrateCompositePrimaryKeys(db *gorm.DB) error {
	// GORM cannot widen a primary key in place. Legacy tables keyed by "id" are
	// rebuilt as (workspace_id, id), copied, and swapped inside the migration
	// sequence; a failure rolls the original table back.
	migrations := []struct {
		table string
		model any
	}{
		{"project_folders", &ProjectFolder{}},
		{"projects", &Project{}},
		{"categories", &Category{}},
		{"kanban_columns", &KanbanColumn{}},
	}
	for _, migration := range migrations {
		if !db.Migrator().HasTable(migration.model) {
			continue
		}
		columns, err := db.Migrator().ColumnTypes(migration.model)
		if err != nil {
			return err
		}
		var primaryKeys []string
		for _, column := range columns {
			if isPrimary, ok := column.PrimaryKey(); ok && isPrimary {
				primaryKeys = append(primaryKeys, column.Name())
			}
		}
		if len(primaryKeys) != 1 || primaryKeys[0] != "id" {
			continue
		}
		tempTable := migration.table + "__composite_migration"
		if db.Migrator().HasTable(tempTable) {
			return fmt.Errorf("temporary migration table %s already exists", tempTable)
		}
		log.Printf("migrating %s to a workspace-scoped composite primary key", migration.table)
		if err := db.Exec("ALTER TABLE " + quoteIdentifier(migration.table) + " RENAME TO " + quoteIdentifier(tempTable)).Error; err != nil {
			return err
		}
		if err := dropSecondaryIndexes(db, tempTable); err != nil {
			rollbackCompositeMigration(db, migration.table, tempTable)
			return err
		}
		if err := db.Migrator().CreateTable(migration.model); err != nil {
			rollbackCompositeMigration(db, migration.table, tempTable)
			return err
		}
		if err := copyTableColumns(db, migration.table, tempTable); err != nil {
			rollbackCompositeMigration(db, migration.table, tempTable)
			return err
		}
		if err := db.Exec("DROP TABLE " + quoteIdentifier(tempTable)).Error; err != nil {
			return err
		}
	}
	return nil
}

func copyTableColumns(db *gorm.DB, target, source string) error {
	// Copy only columns present in both tables so a server upgrade can skip
	// columns that this binary no longer defines.
	sourceColumns, err := tableColumns(db, source)
	if err != nil {
		return err
	}
	targetColumns, err := tableColumns(db, target)
	if err != nil {
		return err
	}
	targetSet := make(map[string]struct{}, len(targetColumns))
	for _, column := range targetColumns {
		targetSet[column] = struct{}{}
	}
	common := make([]string, 0, len(sourceColumns))
	for _, column := range sourceColumns {
		if _, ok := targetSet[column]; ok {
			common = append(common, column)
		}
	}
	if len(common) == 0 {
		return fmt.Errorf("no common columns between %s and %s", source, target)
	}
	quoted := make([]string, len(common))
	for index, column := range common {
		quoted[index] = quoteIdentifier(column)
	}
	columnList := strings.Join(quoted, ", ")
	return db.Exec(
		"INSERT INTO " + quoteIdentifier(target) + " (" + columnList + ") SELECT " + columnList + " FROM " + quoteIdentifier(source),
	).Error
}

func tableColumns(db *gorm.DB, table string) ([]string, error) {
	rows, err := db.Raw("SELECT * FROM " + quoteIdentifier(table) + " LIMIT 0").Rows()
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return rows.Columns()
}

func rollbackCompositeMigration(db *gorm.DB, table, tempTable string) {
	// Restore the original table if any later step fails; the temp table holds
	// the only copy of the pre-migration rows.
	_ = db.Exec("DROP TABLE " + quoteIdentifier(table)).Error
	if err := db.Exec("ALTER TABLE " + quoteIdentifier(tempTable) + " RENAME TO " + quoteIdentifier(table)).Error; err != nil {
		log.Printf("failed to restore %s from %s: %v", table, tempTable, err)
	}
}

func dropSecondaryIndexes(db *gorm.DB, table string) error {
	// Index names are schema-global in SQLite; dropping them before the table is
	// recreated avoids "index already exists" during CreateTable.
	var names []string
	switch db.Dialector.Name() {
	case "sqlite":
		rows, err := db.Raw(
			"SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = ? AND sql IS NOT NULL",
			table,
		).Rows()
		if err != nil {
			return err
		}
		for rows.Next() {
			var name string
			if err := rows.Scan(&name); err != nil {
				rows.Close()
				return err
			}
			names = append(names, name)
		}
		if err := rows.Close(); err != nil {
			return err
		}
		for _, name := range names {
			if err := db.Exec("DROP INDEX " + quoteIdentifier(name)).Error; err != nil {
				return err
			}
		}
	case "mysql":
		rows, err := db.Raw(
			"SELECT DISTINCT INDEX_NAME FROM information_schema.STATISTICS "+
				"WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND INDEX_NAME <> 'PRIMARY'",
			table,
		).Rows()
		if err != nil {
			return err
		}
		for rows.Next() {
			var name string
			if err := rows.Scan(&name); err != nil {
				rows.Close()
				return err
			}
			names = append(names, name)
		}
		if err := rows.Close(); err != nil {
			return err
		}
		for _, name := range names {
			if err := db.Exec(
				"ALTER TABLE " + quoteIdentifier(table) + " DROP INDEX " + quoteIdentifier(name),
			).Error; err != nil {
				return err
			}
		}
	}
	return nil
}

func quoteIdentifier(identifier string) string {
	return "`" + strings.ReplaceAll(identifier, "`", "``") + "`"
}
