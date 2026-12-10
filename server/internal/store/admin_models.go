package store

import "time"

// AdminSession is a web-console session. It is separate from AuthSession: it is
// carried in an HttpOnly cookie, requires a CSRF token for writes, and only
// instance admins can create one.
type AdminSession struct {
	ID            string    `gorm:"primaryKey;size:64"`
	UserID        string    `gorm:"size:64;not null;index"`
	TokenHash     string    `gorm:"size:64;not null;uniqueIndex"`
	CSRFTokenHash string    `gorm:"size:64;not null"`
	ExpiresAt     time.Time `gorm:"not null;index"`
	LastUsedAt    *time.Time
	RevokedAt     *time.Time `gorm:"index"`
	CreatedAt     time.Time  `gorm:"not null"`
	UserAgent     string     `gorm:"size:255;not null;default:''"`
}

// AuditEvent records one auditable API call. IdempotencyKeyHash is a hash, never
// the raw key, and rows are purged after the configured retention period.
type AuditEvent struct {
	ID                 string    `gorm:"primaryKey;size:64"`
	RequestID          string    `gorm:"size:96;not null;index"`
	OccurredAt         time.Time `gorm:"not null;index;index:idx_audit_user_time;index:idx_audit_workspace_time;index:idx_audit_client_time;index:idx_audit_command_time;index:idx_audit_device_time"`
	OccurredDate       string    `gorm:"size:10;not null;index"`
	UserID             string    `gorm:"size:64;index:idx_audit_user_time"`
	WorkspaceID        string    `gorm:"size:64;index:idx_audit_workspace_time"`
	SessionID          string    `gorm:"size:64"`
	ClientKind         string    `gorm:"size:24;not null;default:'unknown';index:idx_audit_client_time"`
	ClientVersion      string    `gorm:"size:32;not null;default:''"`
	Command            string    `gorm:"size:48;not null;default:'';index:idx_audit_command_time"`
	Method             string    `gorm:"size:8;not null"`
	Route              string    `gorm:"size:160;not null"`
	StatusCode         int       `gorm:"not null;index"`
	ErrorCode          string    `gorm:"size:32;not null;default:''"`
	DurationMs         int64     `gorm:"not null"`
	DeviceID           string    `gorm:"size:128;not null;default:'';index:idx_audit_device_time"`
	IdempotencyKeyHash string    `gorm:"size:64;not null;default:''"`
}

// DeviceAuthRequest backs the two-step device login used by the CLI. Only hashes
// of the device and user codes are stored, and ConsumedAt guarantees a single
// token exchange even when polls race.
type DeviceAuthRequest struct {
	ID                  string    `gorm:"primaryKey;size:64"`
	DeviceCodeHash      string    `gorm:"size:64;not null;uniqueIndex"`
	UserCodeHash        string    `gorm:"size:64;not null;index"`
	ClientKind          string    `gorm:"size:24;not null;default:'cli'"`
	DeviceID            string    `gorm:"size:128;not null;default:''"`
	DeviceName          string    `gorm:"size:120;not null;default:''"`
	CreatedAt           time.Time `gorm:"not null"`
	ExpiresAt           time.Time `gorm:"not null;index"`
	ApprovedAt          *time.Time
	ApprovedUserID      *string `gorm:"size:64;index"`
	ConsumedAt          *time.Time
	LastPolledAt        *time.Time
	PollIntervalSeconds int `gorm:"not null;default:2"`
}
