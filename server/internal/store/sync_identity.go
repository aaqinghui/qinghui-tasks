// One database lineage identifies a sync destination across restarts.
// New databases and independent restores must not inherit another installation's
// device authorizations. The original purge boundary is frozen once per workspace.
package store

import (
	"time"

	"github.com/google/uuid"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// SyncInstance is a singleton shared by every replica of the same database.
type SyncInstance struct {
	Slot       int       `gorm:"primaryKey;autoIncrement:false"`
	InstanceID string    `gorm:"size:36;not null"`
	CreatedAt  time.Time `gorm:"not null"`
}

func provisionSyncInstance(db *gorm.DB) error {
	return db.Transaction(func(tx *gorm.DB) error {
		identity := SyncInstance{Slot: 1, InstanceID: uuid.NewString(), CreatedAt: time.Now().UTC()}
		if err := tx.Clauses(clause.OnConflict{DoNothing: true}).Create(&identity).Error; err != nil {
			return err
		}
		return tx.Model(&Workspace{}).Where("purge_boundary IS NULL").UpdateColumn("purge_boundary", gorm.Expr("revision")).Error
	})
}

// RotateSyncInstance is for an offline restore onto a new lineage only.
func RotateSyncInstance(db *gorm.DB) error {
	return db.Transaction(func(tx *gorm.DB) error {
		now := time.Now().UTC()
		if err := tx.Model(&AuthSession{}).Where("revoked_at IS NULL").UpdateColumn("revoked_at", now).Error; err != nil {
			return err
		}
		return tx.Model(&SyncInstance{}).Where("slot = 1").Updates(map[string]any{"instance_id": uuid.NewString(), "created_at": now}).Error
	})
}
