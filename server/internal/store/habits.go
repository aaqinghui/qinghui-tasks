// Habit streams are independent of task cursors. Group IDs also serve as
// durable idempotency receipts. Both indexes include workspace and domain,
// so a journal never shares a row or cursor with ordinary completion facts.
package store

type HabitGroup struct {
	WorkspaceID string `gorm:"primaryKey;size:64;uniqueIndex:idx_habit_revision"`
	Scope       string `gorm:"primaryKey;size:16;uniqueIndex:idx_habit_revision"`
	GroupID     string `gorm:"primaryKey;size:80"`
	Revision    int64  `gorm:"not null;uniqueIndex:idx_habit_revision"`
	Digest      string `gorm:"not null;size:64"`
	Payload     []byte `gorm:"not null;type:longblob"`
}

type HabitState struct {
	WorkspaceID string `gorm:"primaryKey;size:64"`
	Scope       string `gorm:"primaryKey;size:16"`
	EntityKey   string `gorm:"primaryKey;size:192"`
	Owner       string `gorm:"size:80;not null;index"`
	Stamp       string `gorm:"size:80;not null"`
	Payload     []byte `gorm:"not null;type:longblob"`
}
