// Package store defines the GORM models and schema migrations for the Qinghui
// Tasks server. Top-level business rows carry WorkspaceID; child rows such as
// checklist items and reminders are scoped through their task. Project,
// category and board tables use (workspace_id, id) composite keys, so a query
// without a workspace predicate is the main cross-tenant risk to review.
// Deletion uses explicit DeletedAt and PurgedAt timestamps rather than
// gorm.DeletedAt so tombstones stay visible to the restore and sync APIs.
package store

import (
	"database/sql/driver"
	"fmt"
	"strings"
	"time"

	"gorm.io/datatypes"
)

// DateString stores a calendar date as YYYY-MM-DD and maps the empty value to
// SQL NULL, keeping timezone-free dates out of time.Time.
type DateString string

func (d DateString) Value() (driver.Value, error) {
	if d == "" {
		return nil, nil
	}
	return string(d), nil
}

func (d *DateString) Scan(value any) error {
	switch v := value.(type) {
	case nil:
		*d = ""
	case string:
		*d = DateString(v)
	case []byte:
		*d = DateString(string(v))
	case time.Time:
		*d = DateString(v.Format("2006-01-02"))
	default:
		return fmt.Errorf("unsupported date value %T", value)
	}
	return nil
}

// ClockString stores local wall-clock time as HH:mm; seconds are normalized away
// on both read and write so sync comparisons stay stable.
type ClockString string

func (c ClockString) Value() (driver.Value, error) {
	if c == "" {
		return nil, nil
	}
	return normalizeClock(string(c)), nil
}

func (c *ClockString) Scan(value any) error {
	switch v := value.(type) {
	case nil:
		*c = ""
	case string:
		*c = ClockString(normalizeClock(v))
	case []byte:
		*c = ClockString(normalizeClock(string(v)))
	case time.Time:
		*c = ClockString(v.Format("15:04"))
	default:
		return fmt.Errorf("unsupported clock value %T", value)
	}
	return nil
}

func normalizeClock(value string) string {
	value = strings.TrimSpace(value)
	if len(value) > 5 && value[2:3] == ":" {
		return value[:5]
	}
	return value
}

// Workspace is the isolation boundary for all business data. Revision is the
// monotonic sync cursor: every synced write increments it and records a
// SyncChange with the same revision.
type Workspace struct {
	RequiresAlarmFlag bool `gorm:"not null;default:false"`
	PurgeBoundary     *int64
	ID                string    `gorm:"primaryKey;size:64"`
	OwnerUserID       *string   `gorm:"size:64;index"`
	Name              string    `gorm:"size:120;not null"`
	Revision          int64     `gorm:"not null;default:0"`
	CreatedAt         time.Time `gorm:"not null"`
	UpdatedAt         time.Time `gorm:"not null"`
}

type User struct {
	ID           string `gorm:"primaryKey;size:64"`
	Email        string `gorm:"size:320;not null;uniqueIndex"`
	DisplayName  string `gorm:"size:120;not null"`
	PasswordHash string `gorm:"size:255;not null"`
	Status       string `gorm:"size:16;not null;default:'active';index"`
	InstanceRole string `gorm:"size:16;not null;default:'user';index"`
	LastLoginAt  *time.Time
	CreatedAt    time.Time `gorm:"not null"`
	UpdatedAt    time.Time `gorm:"not null"`
}

const (
	InstanceRoleUser  = "user"
	InstanceRoleAdmin = "admin"
)

// WorkspaceMember grants one user access to one workspace. Authorization must
// check this row; the session's WorkspaceID alone is not proof of membership.
type WorkspaceMember struct {
	WorkspaceID string    `gorm:"primaryKey;size:64"`
	UserID      string    `gorm:"primaryKey;size:64;index"`
	Role        string    `gorm:"size:16;not null;default:'owner'"`
	CreatedAt   time.Time `gorm:"not null"`
	UpdatedAt   time.Time `gorm:"not null"`
}

// AuthSession is a bearer session bound to one user and workspace. Only
// TokenHash is stored; RevokedAt is set on logout and password change. The
// workspace is fixed at login time.
type AuthSession struct {
	ID          string    `gorm:"primaryKey;size:64"`
	UserID      string    `gorm:"size:64;not null;index"`
	WorkspaceID string    `gorm:"size:64;not null;index"`
	TokenHash   string    `gorm:"size:64;not null;uniqueIndex"`
	DeviceID    string    `gorm:"size:128;not null;default:''"`
	DeviceName  string    `gorm:"size:120;not null;default:''"`
	ExpiresAt   time.Time `gorm:"not null;index"`
	LastUsedAt  *time.Time
	RevokedAt   *time.Time `gorm:"index"`
	CreatedAt   time.Time  `gorm:"not null"`
}

type ProjectFolder struct {
	ID          string     `gorm:"primaryKey;size:64"`
	WorkspaceID string     `gorm:"primaryKey;size:64;not null;index"`
	ParentID    *string    `gorm:"size:64"`
	Name        string     `gorm:"size:120;not null"`
	Icon        string     `gorm:"size:16;not null;default:''"`
	SortOrder   int        `gorm:"not null;default:0"`
	Collapsed   bool       `gorm:"not null;default:false"`
	Version     int64      `gorm:"not null;default:1"`
	CreatedAt   time.Time  `gorm:"not null"`
	UpdatedAt   time.Time  `gorm:"not null"`
	DeletedAt   *time.Time `gorm:"index"`
}

type Project struct {
	ID          string     `gorm:"primaryKey;size:64"`
	WorkspaceID string     `gorm:"primaryKey;size:64;not null;index"`
	FolderID    *string    `gorm:"size:64"`
	Name        string     `gorm:"size:120;not null"`
	Color       string     `gorm:"size:16;not null;default:'#4772FA'"`
	Icon        string     `gorm:"size:16;not null;default:''"`
	SortOrder   int        `gorm:"not null;default:0"`
	Archived    bool       `gorm:"not null;default:false"`
	Version     int64      `gorm:"not null;default:1"`
	CreatedAt   time.Time  `gorm:"not null"`
	UpdatedAt   time.Time  `gorm:"not null"`
	DeletedAt   *time.Time `gorm:"index"`
}

type Category struct {
	ID          string     `gorm:"primaryKey;size:64"`
	WorkspaceID string     `gorm:"primaryKey;size:64;not null;index"`
	Name        string     `gorm:"size:120;not null"`
	Color       string     `gorm:"size:16;not null"`
	Icon        string     `gorm:"size:16;not null;default:''"`
	SortOrder   int        `gorm:"not null;default:0"`
	Version     int64      `gorm:"not null;default:1"`
	CreatedAt   time.Time  `gorm:"not null"`
	UpdatedAt   time.Time  `gorm:"not null"`
	DeletedAt   *time.Time `gorm:"index"`
}

type SavedFilter struct {
	ID           string         `gorm:"primaryKey;size:64"`
	WorkspaceID  string         `gorm:"size:64;not null;index"`
	Name         string         `gorm:"size:120;not null"`
	CriteriaJSON datatypes.JSON `gorm:"type:json;not null"`
	Version      int64          `gorm:"not null;default:1"`
	CreatedAt    time.Time      `gorm:"not null"`
	UpdatedAt    time.Time      `gorm:"not null"`
	DeletedAt    *time.Time     `gorm:"index"`
}

type KanbanColumn struct {
	ID          string     `gorm:"primaryKey;size:64"`
	WorkspaceID string     `gorm:"primaryKey;size:64;not null;index"`
	ProjectID   string     `gorm:"size:64;not null;index"`
	Name        string     `gorm:"size:120;not null"`
	Color       string     `gorm:"size:16;not null"`
	Icon        string     `gorm:"size:16;not null;default:''"`
	IsFixed     bool       `gorm:"column:is_fixed;not null;default:false"`
	SortOrder   int        `gorm:"not null;default:0"`
	Version     int64      `gorm:"not null;default:1"`
	CreatedAt   time.Time  `gorm:"not null"`
	UpdatedAt   time.Time  `gorm:"not null"`
	DeletedAt   *time.Time `gorm:"index"`
}

func (KanbanColumn) TableName() string { return "kanban_columns" }

type Tag struct {
	PublicID    *string    `gorm:"size:64;uniqueIndex:ux_tag_workspace_public,priority:2"`
	ID          string     `gorm:"primaryKey;size:64"`
	WorkspaceID string     `gorm:"size:64;not null;index;uniqueIndex:ux_tag_workspace_public,priority:1"`
	ProjectID   string     `gorm:"size:64;not null;index"`
	Name        string     `gorm:"size:120;not null"`
	Color       string     `gorm:"size:16;not null;default:'#4772FA'"`
	Version     int64      `gorm:"not null;default:1"`
	CreatedAt   time.Time  `gorm:"not null"`
	UpdatedAt   time.Time  `gorm:"not null"`
	DeletedAt   *time.Time `gorm:"index"`
}

// Task is the synced unit of work. Version is the optimistic-concurrency token;
// DeletedAt marks a restorable tombstone and PurgedAt hides that tombstone from
// the recently-deleted list without physically deleting the row.
type Task struct {
	ScheduleMuted  bool           `gorm:"not null;default:false"`
	PurgeFinal     bool           `gorm:"not null;default:false"`
	PurgeRevision  int64          `gorm:"not null;default:0"`
	ID             string         `gorm:"primaryKey;size:64"`
	WorkspaceID    string         `gorm:"size:64;not null;index"`
	ParentID       *string        `gorm:"size:64;index"`
	ProjectID      string         `gorm:"size:64;not null;index"`
	CategoryID     *string        `gorm:"size:64"`
	KanbanColumnID *string        `gorm:"size:64"`
	Title          string         `gorm:"size:500;not null"`
	Note           string         `gorm:"type:text;not null"`
	URL            *string        `gorm:"type:text"`
	Priority       string         `gorm:"size:16;not null;default:'none'"`
	Pinned         bool           `gorm:"not null;default:false"`
	Status         string         `gorm:"size:16;not null;default:'open'"`
	DeadlineDate   *DateString    `gorm:"type:date"`
	DueDate        *DateString    `gorm:"type:date"`
	DueTime        *ClockString   `gorm:"type:varchar(8)"`
	EndDate        *DateString    `gorm:"type:date"`
	EndTime        *ClockString   `gorm:"type:varchar(8)"`
	Timezone       string         `gorm:"size:64;not null;default:'Asia/Shanghai'"`
	AllDay         bool           `gorm:"not null"`
	SortOrder      int            `gorm:"not null;default:0"`
	RepeatJSON     datatypes.JSON `gorm:"type:json"`
	CompletedAt    *time.Time
	CreatedAt      time.Time       `gorm:"not null"`
	UpdatedAt      time.Time       `gorm:"not null"`
	DeletedAt      *time.Time      `gorm:"index"`
	PurgedAt       *time.Time      `gorm:"index"`
	Version        int64           `gorm:"not null;default:1"`
	UpdatedBy      string          `gorm:"size:64;not null;default:'server'"`
	ChecklistItems []ChecklistItem `gorm:"foreignKey:TaskID;constraint:OnDelete:CASCADE"`
	Reminders      []Reminder      `gorm:"foreignKey:TaskID;constraint:OnDelete:CASCADE"`
	Tags           []Tag           `gorm:"many2many:task_tags;"`
}

type ChecklistItem struct {
	ID        string    `gorm:"primaryKey;size:64"`
	TaskID    string    `gorm:"size:64;not null;index"`
	Title     string    `gorm:"size:500;not null"`
	Completed bool      `gorm:"not null;default:false"`
	SortOrder int       `gorm:"not null;default:0"`
	CreatedAt time.Time `gorm:"not null"`
	UpdatedAt time.Time `gorm:"not null"`
}

type Reminder struct {
	Anchor         string      `gorm:"size:64;not null;default:scheduled"`
	ID             string      `gorm:"primaryKey;size:64"`
	TaskID         string      `gorm:"size:64;not null;index"`
	OccurrenceDate *DateString `gorm:"type:date"`
	TriggerTime    ClockString `gorm:"type:varchar(8);not null"`
	Timezone       string      `gorm:"size:64;not null"`
	Note           string      `gorm:"size:500;not null;default:''"`
	SortOrder      int         `gorm:"not null;default:0"`
	DeliveredAt    *time.Time
	CreatedAt      time.Time `gorm:"not null"`
	UpdatedAt      time.Time `gorm:"not null"`
}

// SyncChange is the append-only oplog. (WorkspaceID, Revision) identifies the
// page position; clients pull rows with revision > cursor in ascending order.
type SyncChange struct {
	Revision      int64          `gorm:"primaryKey;autoIncrement:false"`
	WorkspaceID   string         `gorm:"primaryKey;size:64"`
	EntityType    string         `gorm:"size:32;not null"`
	EntityID      string         `gorm:"size:64;not null;index"`
	Operation     string         `gorm:"size:16;not null"`
	PayloadJSON   datatypes.JSON `gorm:"type:json;not null"`
	EntityVersion int64          `gorm:"not null"`
	ActorID       string         `gorm:"size:64;not null"`
	DeviceID      string         `gorm:"size:64;not null"`
	CreatedAt     time.Time      `gorm:"not null"`
}

// TaskHistoryRow separates immutable facts, expiring text and permanent
// redactions. Sequence is a keyset cursor scoped by the authenticated workspace.
type TaskHistoryRow struct {
	ConfirmedVersion int64  `gorm:"not null;default:0"`
	Sequence         int64  `gorm:"primaryKey;autoIncrement"`
	WorkspaceID      string `gorm:"size:64;not null;uniqueIndex:history_identity;index:history_owner"`
	Kind             string `gorm:"size:16;not null;uniqueIndex:history_identity"`
	Target           string `gorm:"size:128;not null;uniqueIndex:history_identity"`
	TaskID           string `gorm:"size:64;not null;index:history_owner"`
	Body             string `gorm:"type:longtext;not null"`
	Expires          *int64 `gorm:"index"`
}

// HistoryPolicy tracks explicit lifetime changes for accepted and late text.
type HistoryPolicy struct {
	WorkspaceID string `gorm:"primaryKey;size:64"`
	EventID     string `gorm:"size:128;not null"`
	Stamp       int64  `gorm:"not null"`
	Days        int    `gorm:"not null"`
}

// HistorySegment is unpublished transit state, purged on commit or expiry.
type HistorySegment struct {
	BatchID     string `gorm:"primaryKey;size:64"`
	Position    int    `gorm:"primaryKey;autoIncrement:false"`
	Parts       int
	WorkspaceID string    `gorm:"size:64;index"`
	Payload     string    `gorm:"type:longtext;not null"`
	CreatedAt   time.Time `gorm:"index"`
}

// MutationReceipt deduplicates sync push mutations. MutationID is the stored
// key (workspace-scoped since v6); Operation and EntityID let the server reject
// a key reused for a different edit instead of replaying the old result.
type MutationReceipt struct {
	DeleteIntent  string    `gorm:"size:64"`
	RestoreIntent string    `gorm:"size:64"`
	EntityID      string    `gorm:"size:64"`
	Operation     string    `gorm:"size:16"`
	MutationID    string    `gorm:"primaryKey;size:128"`
	WorkspaceID   string    `gorm:"size:64;not null;index"`
	DeviceID      string    `gorm:"size:64;not null"`
	Revision      int64     `gorm:"not null"`
	CreatedAt     time.Time `gorm:"not null"`
}

// FilterSyncReceipt makes a filter create/update replay safe when the client sends a mutation id.
type FilterSyncReceipt struct {
	WorkspaceID  string         `gorm:"primaryKey;size:64"`
	MutationKey  string         `gorm:"primaryKey;size:64"`
	FilterID     string         `gorm:"size:64;not null"`
	Name         string         `gorm:"size:120;not null"`
	CriteriaJSON datatypes.JSON `gorm:"type:json;not null"`
	Deleted      bool           `gorm:"not null"`
	CreatedAt    time.Time      `gorm:"not null"`
}

// Project writes keep the original reply even after a later rename.
type ProjectWriteReceipt struct {
	FolderID        *string   `gorm:"size:64"`
	SortOrder       int       `gorm:"not null;default:0"`
	MetadataStored  bool      `gorm:"not null;default:false"`
	WorkspaceID     string    `gorm:"primaryKey;size:64"`
	MutationKey     string    `gorm:"primaryKey;size:64"`
	ProjectID       string    `gorm:"size:64;not null"`
	Name            string    `gorm:"size:120;not null"`
	Color           string    `gorm:"size:16;not null;default:'#4772FA'"`
	Archived        bool      `gorm:"not null;default:false"`
	BaseVersion     int64     `gorm:"not null"`
	ClientUpdatedAt int64     `gorm:"not null"`
	Version         int64     `gorm:"not null"`
	ModifiedAt      int64     `gorm:"not null"`
	Revision        int64     `gorm:"not null"`
	CreatedAt       time.Time `gorm:"not null"`
}

// OrganizerDocument stores the editable, versioned snapshot of one day plan or template.
type OrganizerDocument struct {
	WorkspaceID string         `gorm:"primaryKey;size:64;not null"`
	Kind        string         `gorm:"primaryKey;size:24;not null"`
	ID          string         `gorm:"primaryKey;size:64;not null"`
	Data        datatypes.JSON `gorm:"type:json;not null"`
	Version     int64          `gorm:"not null"`
	UpdatedAt   time.Time      `gorm:"not null"`
}

// The original result survives later changes and process restarts.
type OrganizerReceipt struct {
	WorkspaceID string         `gorm:"primaryKey;size:64;not null"`
	MutationKey string         `gorm:"primaryKey;size:64;not null"`
	IntentHash  string         `gorm:"size:64;not null"`
	Result      datatypes.JSON `gorm:"type:json;not null"`
}

// SchemaMigration records a schema version applied by this deployment.
// FirstOrCreate keeps repeated startups idempotent.
type SchemaMigration struct {
	Version   int    `gorm:"primaryKey;autoIncrement:false"`
	AppliedAt string `gorm:"size:64;not null"`
}

// ExternalSubscription points at a read-only ICS or CalDAV feed. The URL and
// secret are encrypted with the instance key; Status/LastError expose the last
// refresh outcome without surfacing credentials.
type ExternalSubscription struct {
	ID           string `gorm:"primaryKey;size:64"`
	WorkspaceID  string `gorm:"size:64;not null;index"`
	Kind         string `gorm:"size:16;not null;index"`
	Name         string `gorm:"size:120;not null"`
	URLEncrypted string `gorm:"column:url_encrypted;type:text;not null"`
	Username     string `gorm:"size:255;not null;default:''"`
	SecretEnc    string `gorm:"type:text;not null"`
	Color        string `gorm:"size:16;not null;default:'#5479D4'"`
	Enabled      bool   `gorm:"not null"`
	Status       string `gorm:"size:24;not null;default:'pending'"`
	LastError    string `gorm:"type:text;not null"`
	LastSyncedAt *time.Time
	CreatedAt    time.Time          `gorm:"not null"`
	UpdatedAt    time.Time          `gorm:"not null"`
	Calendars    []ExternalCalendar `gorm:"foreignKey:SubscriptionID;constraint:OnDelete:CASCADE"`
}

// ExternalCalendar is a cached calendar discovered inside a subscription.
// ReadOnly mirrors the source's capability; the application never writes back.
type ExternalCalendar struct {
	ID             string    `gorm:"primaryKey;size:96"`
	WorkspaceID    string    `gorm:"size:64;not null;index"`
	SubscriptionID string    `gorm:"size:64;not null;index"`
	RemoteID       string    `gorm:"size:512;not null"`
	Name           string    `gorm:"size:200;not null"`
	Description    string    `gorm:"type:text;not null"`
	Color          string    `gorm:"size:16;not null;default:'#5479D4'"`
	Enabled        bool      `gorm:"not null"`
	ReadOnly       bool      `gorm:"not null"`
	CreatedAt      time.Time `gorm:"not null"`
	UpdatedAt      time.Time `gorm:"not null"`
}

// ExternalEvent is the cached, unexpanded VEVENT. RRules/RDates/ExDates hold raw
// RFC 5545 strings; expansion happens at query time and never produces task rows.
type ExternalEvent struct {
	ID           string         `gorm:"primaryKey;size:160"`
	WorkspaceID  string         `gorm:"size:64;not null;index"`
	CalendarID   string         `gorm:"size:96;not null;index"`
	UID          string         `gorm:"size:512;not null;index"`
	RecurrenceID string         `gorm:"size:64;not null;default:'';index"`
	ETag         string         `gorm:"size:255;not null;default:''"`
	Summary      string         `gorm:"size:1000;not null;default:''"`
	Description  string         `gorm:"type:text;not null"`
	Location     string         `gorm:"type:text;not null"`
	StartAt      time.Time      `gorm:"not null;index"`
	EndAt        time.Time      `gorm:"not null"`
	AllDay       bool           `gorm:"not null;default:false"`
	Timezone     string         `gorm:"size:64;not null;default:'UTC'"`
	RRules       datatypes.JSON `gorm:"type:json"`
	RDates       datatypes.JSON `gorm:"type:json"`
	ExDates      datatypes.JSON `gorm:"type:json"`
	Status       string         `gorm:"size:32;not null;default:'confirmed'"`
	URL          string         `gorm:"type:text;not null"`
	SourceName   string         `gorm:"size:200;not null;default:''"`
	CreatedAt    time.Time      `gorm:"not null"`
	UpdatedAt    time.Time      `gorm:"not null"`
}

// FileCalendar stores a normalized, explicitly shared static calendar.
type FileCalendar struct {
	WorkspaceID string `gorm:"primaryKey;size:64"`
	ID          string `gorm:"primaryKey;size:36"`
	Version     int64
	Metadata    string `gorm:"type:text"`
	Content     string `gorm:"type:longtext"`
	Deleted     bool
}

// FileCalendarReceipt stores hashes only, never deleted calendar bodies.
type FileCalendarReceipt struct {
	WorkspaceID string `gorm:"primaryKey;size:64"`
	MutationID  string `gorm:"primaryKey;size:100"`
	Fingerprint string `gorm:"size:64"`
	Version     int64
}
