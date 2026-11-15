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

func Migrate(db *gorm.DB) error {
	if err := db.AutoMigrate(
		&Workspace{}, &ProjectFolder{}, &Project{}, &Category{}, &SavedFilter{},
		&KanbanColumn{}, &Tag{}, &Task{}, &ChecklistItem{}, &Reminder{},
		&SyncChange{}, &MutationReceipt{}, &SchemaMigration{},
		&ExternalSubscription{}, &ExternalCalendar{}, &ExternalEvent{},
	); err != nil {
		return err
	}
	migration := SchemaMigration{Version: 2, AppliedAt: "2026-11-16T00:00:00Z"}
	if err := db.FirstOrCreate(&migration, SchemaMigration{Version: 2}).Error; err != nil {
		return err
	}
	log.Printf("database schema ready")
	return nil
}
