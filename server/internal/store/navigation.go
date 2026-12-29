// Navigation heads are isolated from the task and habit revision streams.
// Each writer owns a single versioned record in the authenticated workspace.
// The tuple (workspace, writer, sequence) identifies a retry.
package store

type NavigationHead struct {
	UserID      string `gorm:"primaryKey;size:64"`
	WorkspaceID string `gorm:"primaryKey;size:64"`
	Writer      string `gorm:"primaryKey;size:36"`
	Sequence    int64  `gorm:"not null"`
	Digest      string `gorm:"size:64;not null"`
	Body        []byte `gorm:"not null;type:longblob"`
}
