// Matrix rules are personal even when workspace members share tasks.
// Receipts keep only the intent digest and accepted version. Retrying a
// request reconstructs the original response without a second document copy.
package store

type PersonalMatrix struct {
	WorkspaceID string `gorm:"primaryKey;size:64;not null"`
	UserID      string `gorm:"primaryKey;size:64;not null"`
	Version     int64  `gorm:"not null"`
	Document    string `gorm:"type:longtext;not null"`
}

type MatrixReceipt struct {
	WorkspaceID string `gorm:"primaryKey;size:64;not null"`
	UserID      string `gorm:"primaryKey;size:64;not null"`
	MutationKey string `gorm:"primaryKey;size:64;not null"`
	IntentHash  string `gorm:"size:64;not null"`
	Version     int64  `gorm:"not null"`
}
