package store

import (
	"path/filepath"
	"testing"
	"time"
)

func TestIdentityPersistsUntilExplicitRotation(t *testing.T) {
	db, err := Open("sqlite://" + filepath.Join(t.TempDir(), "identity.db"))
	if err != nil {
		t.Fatal(err)
	}
	sql, _ := db.DB()
	defer sql.Close()
	if err = db.AutoMigrate(&Workspace{}); err != nil {
		t.Fatal(err)
	}
	if err = db.Create(&Workspace{ID: "test-space", Name: "test", Revision: 17, CreatedAt: time.Now(), UpdatedAt: time.Now()}).Error; err != nil {
		t.Fatal(err)
	}
	identity := func() string {
		if err := Migrate(db); err != nil {
			t.Fatal(err)
		}
		var instance SyncInstance
		if err := db.First(&instance).Error; err != nil {
			t.Fatal(err)
		}
		var w Workspace
		if err := db.First(&w).Error; err != nil || w.PurgeBoundary == nil || *w.PurgeBoundary != 17 {
			t.Fatal("wrong cutover revision", err)
		}
		return instance.InstanceID
	}
	before := identity()
	db.Model(&Workspace{}).Where("id=?", "test-space").Update("revision", 31)
	if before == "" || before != identity() {
		t.Fatal("migration changed identity")
	}
	if err := RotateSyncInstance(db); err != nil {
		t.Fatal(err)
	}
	if before == identity() {
		t.Fatal("restored database reused authorized identity")
	}
}
