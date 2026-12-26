// Wire types of the HTTP API. JSON tags are the contract shared with the Android
// and HarmonyOS clients; keep them backward compatible by adding optional fields
// instead of renaming existing ones. Repeat stays raw JSON so a client can
// round-trip rule fields it does not understand.

package api

import "encoding/json"

type User struct {
	ID           string `json:"id"`
	Email        string `json:"email"`
	DisplayName  string `json:"displayName"`
	InstanceRole string `json:"instanceRole,omitempty"`
}

type Workspace struct {
	ID       string `json:"id"`
	Name     string `json:"name"`
	Revision int64  `json:"revision"`
}

type AuthResponse struct {
	Token     string    `json:"token"`
	ExpiresAt string    `json:"expiresAt"`
	User      User      `json:"user"`
	Workspace Workspace `json:"workspace"`
}

type Me struct {
	UserID        string   `json:"userId"`
	Email         string   `json:"email"`
	DisplayName   string   `json:"displayName"`
	InstanceRole  string   `json:"instanceRole"`
	WorkspaceID   string   `json:"workspaceId"`
	WorkspaceName string   `json:"workspaceName"`
	Revision      int64    `json:"revision"`
	Scopes        []string `json:"scopes"`
	Session       struct {
		ID        string `json:"id"`
		ExpiresAt string `json:"expiresAt"`
	} `json:"session"`
}

type Task struct {
	ID             string          `json:"id"`
	WorkspaceID    string          `json:"workspaceId"`
	ParentID       *string         `json:"parentId"`
	ProjectID      string          `json:"projectId"`
	ProjectName    string          `json:"projectName,omitempty"`
	CategoryID     *string         `json:"categoryId"`
	KanbanColumnID *string         `json:"kanbanColumnId"`
	Title          string          `json:"title"`
	Note           string          `json:"note"`
	URL            *string         `json:"url"`
	Priority       string          `json:"priority"`
	Pinned         bool            `json:"pinned"`
	Completed      bool            `json:"completed"`
	Status         string          `json:"status"`
	DeadlineDate   *string         `json:"deadlineDate"`
	DueDate        *string         `json:"dueDate"`
	DueTime        *string         `json:"dueTime"`
	EndDate        *string         `json:"endDate"`
	EndTime        *string         `json:"endTime"`
	Timezone       string          `json:"timezone"`
	AllDay         bool            `json:"allDay"`
	SortOrder      int64           `json:"sortOrder"`
	CompletedAt    *string         `json:"completedAt"`
	CreatedAt      string          `json:"createdAt"`
	UpdatedAt      string          `json:"updatedAt"`
	DeletedAt      *string         `json:"deletedAt"`
	PurgedAt       *string         `json:"purgedAt"`
	Version        int64           `json:"version"`
	UpdatedBy      string          `json:"updatedBy"`
	ChecklistItems []ChecklistItem `json:"checklistItems"`
	ReminderTimes  []string        `json:"reminderTimes"`
	TagIDs         []string        `json:"tagIds"`
	TagNames       []string        `json:"tagNames"`
	Repeat         json.RawMessage `json:"repeat"`
}

type ChecklistItem struct {
	ID        string `json:"id"`
	Title     string `json:"title"`
	Completed bool   `json:"completed"`
	SortOrder int    `json:"sortOrder"`
}

type TaskList struct {
	Tasks          []Task          `json:"tasks"`
	Revision       int64           `json:"revision"`
	Truncated      bool            `json:"truncated,omitempty"`
	ExternalEvents []ExternalEvent `json:"externalEvents"`
	External       ExternalMeta    `json:"external"`
	Warnings       []string        `json:"warnings,omitempty"`
}

// ExternalMeta explains whether the external-calendar half of task list is usable.
type ExternalMeta struct {
	Status       string `json:"status"`
	From         string `json:"from"`
	To           string `json:"to"`
	Truncated    bool   `json:"truncated"`
	ReadOnly     bool   `json:"readOnly"`
	Available    bool   `json:"available"`
	Reason       string `json:"reason,omitempty"`
	FetchedAt    string `json:"fetchedAt,omitempty"`
	CoverageFrom string `json:"coverageFrom,omitempty"`
	CoverageTo   string `json:"coverageTo,omitempty"`
}

type TaskResponse struct {
	Task     Task  `json:"task"`
	Revision int64 `json:"revision"`
	Replayed bool  `json:"replayed"`
}

type ProjectSnapshot struct {
	ID         string `json:"id"`
	Name       string `json:"name"`
	Color      string `json:"color"`
	Archived   bool   `json:"archived"`
	Version    int64  `json:"version"`
	ModifiedAt int64  `json:"modifiedAt"`
}

type ProjectWriteResult struct {
	Revision int64           `json:"revision"`
	Project  ProjectSnapshot `json:"project"`
}

type OrganizerEntity struct {
	Kind       string          `json:"kind"`
	ID         string          `json:"id"`
	Version    int64           `json:"version"`
	ModifiedAt int64           `json:"modifiedAt"`
	Data       json.RawMessage `json:"data"`
}

type OrganizerResult struct {
	Revision int64           `json:"revision"`
	Entity   OrganizerEntity `json:"entity"`
}

type FilterItem struct {
	ID        string          `json:"id"`
	Name      string          `json:"name"`
	Criteria  json.RawMessage `json:"criteria"`
	UpdatedAt int64           `json:"updatedAt"`
	Version   int64           `json:"version"`
	Deleted   bool            `json:"deleted"`
}

type FilterSyncResult struct {
	Revision int64        `json:"revision"`
	Filters  []FilterItem `json:"filters"`
}

// AgentResponse is the envelope returned by /v1/agent/commands. It is an
// agent-facing contract: keep the shape stable and only add optional fields.
type AgentResponse struct {
	Command      string         `json:"command"`
	Confirmation string         `json:"confirmation"`
	Task         *Task          `json:"task"`
	Parsed       map[string]any `json:"parsed,omitempty"`
	Replayed     bool           `json:"replayed"`
	Warnings     []string       `json:"warnings,omitempty"`
}

type DeviceStartResponse struct {
	DeviceCode      string `json:"deviceCode"`
	UserCode        string `json:"userCode"`
	VerificationURI string `json:"verificationUri"`
	ExpiresAt       string `json:"expiresAt"`
	Interval        int    `json:"interval"`
}

type DeviceTokenResponse struct {
	Status    string    `json:"status,omitempty"`
	Interval  int       `json:"interval,omitempty"`
	ExpiresAt string    `json:"expiresAt,omitempty"`
	Token     string    `json:"token,omitempty"`
	User      User      `json:"user,omitempty"`
	Workspace Workspace `json:"workspace,omitempty"`
}

type Metadata struct {
	Revision     int64           `json:"revision"`
	Projects     []MetadataItem  `json:"projects"`
	Categories   []MetadataItem  `json:"categories"`
	Folders      []MetadataItem  `json:"folders"`
	KanbanStatus []MetadataItem  `json:"kanbanStatuses"`
	Filters      []MetadataItem  `json:"filters"`
	Raw          json.RawMessage `json:"-"`
}

type MetadataItem struct {
	ID       string `json:"id"`
	Name     string `json:"name"`
	Color    string `json:"color"`
	Icon     string `json:"icon"`
	Archived bool   `json:"archived"`
	Version  int64  `json:"version"`
}

// ExternalEvent is one expanded read-only event from an ICS/WebCal/CalDAV subscription.
type ExternalEvent struct {
	ID             string `json:"id"`
	SubscriptionID string `json:"subscriptionId"`
	CalendarID     string `json:"calendarId"`
	CalendarName   string `json:"calendarName"`
	CalendarColor  string `json:"calendarColor"`
	UID            string `json:"uid"`
	RecurrenceID   string `json:"recurrenceId,omitempty"`
	Title          string `json:"title"`
	Description    string `json:"description"`
	Location       string `json:"location"`
	StartDate      string `json:"startDate"`
	EndDate        string `json:"endDate"`
	StartTime      string `json:"startTime,omitempty"`
	EndTime        string `json:"endTime,omitempty"`
	AllDay         bool   `json:"allDay"`
	Timezone       string `json:"timezone"`
	Status         string `json:"status"`
	URL            string `json:"url,omitempty"`
	SourceName     string `json:"sourceName"`
	Recurring      bool   `json:"recurring"`
	ReadOnly       bool   `json:"readOnly"`
	Source         string `json:"source"`
}

type ExternalEventList struct {
	Events []ExternalEvent `json:"events"`
	From   string          `json:"from"`
	To     string          `json:"to"`
}
