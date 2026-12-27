//go:build historymysql

// Run only with the temporary socket fixture. Never connect to an existing
// application server. Exercise strict MySQL with a previous TEXT column.
// Repeating the migration and receipt read must preserve the complete body.
package store

import (
	"gorm.io/driver/mysql"
	"gorm.io/gorm"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestHistoryMySQLWidth(t *testing.T) {
	socket := os.Getenv("QH_TEST_SOCKET")
	if !strings.HasPrefix(filepath.Base(filepath.Dir(socket)), "qh-history-") || filepath.Base(socket) != "mysql.sock" {
		t.Fatal("isolated test socket required")
	}
	db, err := gorm.Open(mysql.Open("root@unix("+socket+")/qh_test?parseTime=true&charset=utf8mb4"), &gorm.Config{})
	if err != nil {
		t.Fatal(err)
	}
	if err = db.Exec("CREATE TABLE task_history_rows (sequence BIGINT PRIMARY KEY AUTO_INCREMENT,body TEXT NOT NULL)").Error; err != nil {
		t.Fatal(err)
	}
	if err = db.AutoMigrate(&TaskHistoryRow{}); err != nil {
		t.Fatal(err)
	}
	body := strings.Repeat("原稿🌱", 24000)
	r := TaskHistoryRow{WorkspaceID: "test", Kind: "text", Target: "evt", TaskID: "task", Body: body}
	if err = db.Create(&r).Error; err != nil {
		t.Fatal(err)
	}
	if err = db.AutoMigrate(&TaskHistoryRow{}); err != nil {
		t.Fatal(err)
	}
	var got TaskHistoryRow
	if err = db.First(&got, r.Sequence).Error; err != nil || got.Body != body {
		t.Fatal("long version changed", err)
	}
}
