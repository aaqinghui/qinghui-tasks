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
	Tasks    []Task `json:"tasks"`
	Revision int64  `json:"revision"`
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
