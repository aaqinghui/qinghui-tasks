package httpapi

import (
	"path/filepath"
	"testing"
	"time"

	"github.com/qinghui/tasks-server/internal/config"
	"github.com/qinghui/tasks-server/internal/external"
	"github.com/qinghui/tasks-server/internal/secure"
	"github.com/qinghui/tasks-server/internal/store"
)

func TestEnsureWorkspacePromotesExistingOwnerWhenNoAdminExists(t *testing.T) {
	path := filepath.Join(t.TempDir(), "legacy.db")
	db, err := store.Open("sqlite://" + path)
	if err != nil {
		t.Fatal(err)
	}
	defer func() {
		sqlDB, _ := db.DB()
		if sqlDB != nil {
			_ = sqlDB.Close()
		}
	}()
	if err := store.Migrate(db); err != nil {
		t.Fatal(err)
	}
	now := time.Now().UTC()
	user := store.User{
		ID: "user_legacy", Email: "legacy@example.com", DisplayName: "Legacy",
		PasswordHash: "unused", Status: "active", InstanceRole: store.InstanceRoleUser,
		CreatedAt: now, UpdatedAt: now,
	}
	if err := db.Create(&user).Error; err != nil {
		t.Fatal(err)
	}
	owner := user.ID
	workspace := store.Workspace{
		ID: "ws_default", OwnerUserID: &owner, Name: "Legacy Workspace",
		CreatedAt: now, UpdatedAt: now,
	}
	if err := db.Create(&workspace).Error; err != nil {
		t.Fatal(err)
	}
	cfg := config.Config{
		WorkspaceID: "ws_default", Timezone: time.UTC, TimezoneName: "UTC",
		SecretMaterial: "test", AdminSessionHours: 12, AuditRetentionDays: 30,
	}
	manager := &external.Manager{DB: db, Box: secure.New(cfg.SecretMaterial), Timezone: cfg.TimezoneName}
	if err := EnsureWorkspace(db, cfg, manager); err != nil {
		t.Fatal(err)
	}
	var loaded store.User
	if err := db.Where("id = ?", user.ID).First(&loaded).Error; err != nil {
		t.Fatal(err)
	}
	if loaded.InstanceRole != store.InstanceRoleAdmin {
		t.Fatalf("instance role = %q", loaded.InstanceRole)
	}
}
