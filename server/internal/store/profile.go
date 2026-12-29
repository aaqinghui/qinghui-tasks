// A nickname is scoped to the signed-in user and workspace, not the login.
// The latest version holds the current value. Old versions keep only receipts.
// Concurrent writers are serialized under the workspace transaction.
package store

type ProfileChange struct {
	WorkspaceID string `gorm:"primaryKey;size:64;uniqueIndex:idx_profile_revision"`
	UserID      string `gorm:"primaryKey;size:64;uniqueIndex:idx_profile_revision"`
	OperationID string `gorm:"primaryKey;size:36"`
	Revision    int64  `gorm:"not null;uniqueIndex:idx_profile_revision"`
	Digest      string `gorm:"not null;size:64"`
	Nickname    string `gorm:"not null;type:text"`
}
