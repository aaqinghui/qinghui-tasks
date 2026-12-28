// Request and response shapes for task, sync, agent and external-calendar
// endpoints. Field names are the wire contract shared with the Android and
// HarmonyOS clients: add optional fields instead of renaming existing ones.

package httpapi

import (
	"encoding/json"
	"time"
)

type checklistInput struct {
	ID        string `json:"id"`
	Title     string `json:"title"`
	Completed bool   `json:"completed"`
	SortOrder int    `json:"sortOrder"`
}

type tagInput struct {
	ID    string `json:"id"`
	Name  string `json:"name"`
	Color string `json:"color"`
}

type taskCreate struct {
	unknownCompletion bool

	ID                      string           `json:"id"`
	ParentID                *string          `json:"parentId"`
	ProjectID               string           `json:"projectId"`
	ProjectName             string           `json:"projectName"`
	CategoryID              *string          `json:"categoryId"`
	KanbanColumnID          *string          `json:"kanbanColumnId"`
	Title                   string           `json:"title"`
	Note                    string           `json:"note"`
	URL                     *string          `json:"url"`
	Priority                string           `json:"priority"`
	Pinned                  bool             `json:"pinned"`
	Completed               bool             `json:"completed"`
	Status                  string           `json:"status"`
	DeadlineDate            *string          `json:"deadlineDate"`
	DueDate                 *string          `json:"dueDate"`
	DueTime                 *string          `json:"dueTime"`
	EndDate                 *string          `json:"endDate"`
	EndTime                 *string          `json:"endTime"`
	Timezone                string           `json:"timezone"`
	AllDay                  *bool            `json:"allDay"`
	SortOrder               int              `json:"sortOrder"`
	CreatedAt               *string          `json:"createdAt"`
	CompletedAt             *string          `json:"completedAt"`
	ChecklistItems          []checklistInput `json:"checklistItems"`
	ScheduleReminderEnabled *bool            `json:"scheduleReminderEnabled"`
	ReminderAnchors         []string         `json:"reminderAnchors"`
	ReminderTimes           []string         `json:"reminderTimes"`
	TagIDs                  []string         `json:"tagIds"`
	TagNames                []string         `json:"tagNames"`
	Tags                    []tagInput       `json:"tags"`
	Repeat                  json.RawMessage  `json:"repeat"`
}

type taskPatch struct {
	unknownCompletion bool

	ParentID                *string           `json:"parentId"`
	ProjectID               *string           `json:"projectId"`
	ProjectName             *string           `json:"projectName"`
	CategoryID              *string           `json:"categoryId"`
	KanbanColumnID          *string           `json:"kanbanColumnId"`
	Title                   *string           `json:"title"`
	Note                    *string           `json:"note"`
	URL                     *string           `json:"url"`
	Priority                *string           `json:"priority"`
	Pinned                  *bool             `json:"pinned"`
	Completed               *bool             `json:"completed"`
	CompletedAt             *string           `json:"completedAt"`
	Status                  *string           `json:"status"`
	DeadlineDate            *string           `json:"deadlineDate"`
	DueDate                 *string           `json:"dueDate"`
	DueTime                 *string           `json:"dueTime"`
	EndDate                 *string           `json:"endDate"`
	EndTime                 *string           `json:"endTime"`
	Timezone                *string           `json:"timezone"`
	AllDay                  *bool             `json:"allDay"`
	SortOrder               *int              `json:"sortOrder"`
	Version                 int64             `json:"version"`
	ChecklistItems          *[]checklistInput `json:"checklistItems"`
	ScheduleReminderEnabled *bool             `json:"scheduleReminderEnabled"`
	ReminderAnchors         []string          `json:"reminderAnchors"`
	ReminderTimes           *[]string         `json:"reminderTimes"`
	TagIDs                  *[]string         `json:"tagIds"`
	TagNames                *[]string         `json:"tagNames"`
	Tags                    *[]tagInput       `json:"tags"`
	Repeat                  json.RawMessage   `json:"repeat"`

	// SortOrderExplicit distinguishes an explicit zero from older clients that
	// always sent zero on edits, where zero meant "unchanged".
	SortOrderExplicit bool `json:"sortOrderExplicit"`
}

type completeRequest struct {
	Completed bool  `json:"completed"`
	Version   int64 `json:"version"`
}

type taskStateRequest struct {
	Version int64 `json:"version"`
}

type moveRequest struct {
	ProjectID string `json:"projectId"`
	Version   int64  `json:"version"`
}

type savedFilterInput struct {
	ID         string          `json:"id"`
	MutationID string          `json:"mutationId,omitempty"`
	Name       string          `json:"name"`
	Criteria   json.RawMessage `json:"criteria"`
	UpdatedAt  int64           `json:"updatedAt"`
	Version    int64           `json:"version"`
	Deleted    bool            `json:"deleted"`
}

type filterSyncRequest struct {
	Filters []savedFilterInput `json:"filters"`
}

type syncMutation struct {
	History     []map[string]any `json:"history"`
	MutationID  string           `json:"mutationId"`
	EntityType  string           `json:"entityType"`
	EntityID    string           `json:"entityId"`
	Op          string           `json:"op"`
	BaseVersion int64            `json:"baseVersion"`
	Entity      json.RawMessage  `json:"entity"`
}

type syncPushRequest struct {
	BaseRevision int64          `json:"baseRevision"`
	DeviceID     string         `json:"deviceId"`
	Mutations    []syncMutation `json:"mutations"`
}

type syncPullRequest struct {
	SinceRevision   int64  `json:"sinceRevision"`
	DeviceID        string `json:"deviceId"`
	Limit           int    `json:"limit"`
	IncludeProjects bool   `json:"includeProjects"`
}

type agentRequest struct {
	Text           string `json:"text"`
	Timezone       string `json:"timezone"`
	DryRun         bool   `json:"dryRun"`
	IdempotencyKey string `json:"idempotencyKey"`
}

type registerRequest struct {
	Email       string `json:"email"`
	Password    string `json:"password"`
	DisplayName string `json:"displayName"`
	DeviceName  string `json:"deviceName"`
}

type loginRequest struct {
	Email      string `json:"email"`
	Password   string `json:"password"`
	DeviceName string `json:"deviceName"`
}

type changePasswordRequest struct {
	CurrentPassword string `json:"currentPassword"`
	NewPassword     string `json:"newPassword"`
}

type externalCreateRequest struct {
	Kind     string `json:"kind"`
	Name     string `json:"name"`
	URL      string `json:"url"`
	Username string `json:"username"`
	Password string `json:"password"`
	Color    string `json:"color"`
	Enabled  *bool  `json:"enabled"`
}

type externalPatchRequest struct {
	Name     *string `json:"name"`
	URL      *string `json:"url"`
	Username *string `json:"username"`
	Password *string `json:"password"`
	Color    *string `json:"color"`
	Enabled  *bool   `json:"enabled"`
}

type externalCalendarPatchRequest struct {
	Name    *string `json:"name"`
	Color   *string `json:"color"`
	Enabled *bool   `json:"enabled"`
}

func iso(value time.Time) string {
	if value.IsZero() {
		return ""
	}
	return value.UTC().Format(time.RFC3339)
}

func isoPtr(value *time.Time) any {
	if value == nil {
		return nil
	}
	return iso(*value)
}

func millis(value time.Time) int64 {
	if value.IsZero() {
		return 0
	}
	return value.UnixMilli()
}

func ptrString(value *string) any {
	if value == nil || *value == "" {
		return nil
	}
	return *value
}

func ptrDate(value *storeDateString) any {
	if value == nil || *value == "" {
		return nil
	}
	return string(*value)
}

func ptrClock(value *storeClockString) any {
	if value == nil || *value == "" {
		return nil
	}
	return string(*value)
}
