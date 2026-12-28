// Task CRUD and the task half of the mobile sync protocol. Updates are
// optimistic: patch, complete and move require the caller's version and return
// CONFLICT instead of overwriting a newer edit; delete matches it when supplied.
// Delete is a tombstone kept for restore; purge only marks the tombstone hidden.
// Accepted writes append a SyncChange so pull cursors observe the same state.

package httpapi

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

var errInvariant = errors.New("invariant violation")

func parseDate(value *string) (*store.DateString, error) {
	if value == nil || strings.TrimSpace(*value) == "" {
		return nil, nil
	}
	parsed, err := time.Parse("2006-01-02", strings.TrimSpace(*value))
	if err != nil {
		return nil, err
	}
	result := store.DateString(parsed.Format("2006-01-02"))
	return &result, nil
}

func parseClock(value *string) (*store.ClockString, error) {
	if value == nil || strings.TrimSpace(*value) == "" {
		return nil, nil
	}
	raw := strings.TrimSpace(*value)
	layouts := []string{"15:04", "15:04:05"}
	for _, layout := range layouts {
		if parsed, err := time.Parse(layout, raw); err == nil {
			result := store.ClockString(parsed.Format("15:04"))
			return &result, nil
		}
	}
	return nil, fmt.Errorf("invalid time %q", raw)
}

func validTimezone(name string) bool {
	if strings.TrimSpace(name) == "" {
		return false
	}
	_, err := time.LoadLocation(name)
	return err == nil
}

// validateClockRange requires endTime >= dueTime when both clocks fall on the same day.
func validateClockRange(dueDate *store.DateString, dueTime *store.ClockString, endDate *store.DateString, endTime *store.ClockString) error {
	if dueTime == nil || endTime == nil {
		return nil
	}
	if dueDate != nil && endDate != nil && string(*endDate) > string(*dueDate) {
		return nil
	}
	if string(*endTime) < string(*dueTime) {
		return fmt.Errorf("endTime must not be before dueTime on the same day")
	}
	return nil
}

func nullableString(value string) *string {
	value = strings.TrimSpace(value)
	if value == "" {
		return nil
	}
	return &value
}

func nullablePointer(value *string) *string {
	if value == nil || strings.TrimSpace(*value) == "" {
		return nil
	}
	trimmed := strings.TrimSpace(*value)
	return &trimmed
}

func repeatJSON(raw json.RawMessage) (datatypes.JSON, error) {
	trimmed := strings.TrimSpace(string(raw))
	if trimmed == "" || trimmed == "null" {
		return nil, nil
	}
	var object map[string]any
	if err := json.Unmarshal(raw, &object); err != nil {
		return nil, fmt.Errorf("repeat must be a JSON object")
	}
	if !validRepeatRule(object) {
		return nil, fmt.Errorf("invalid repeat rule")
	}
	return datatypes.JSON(append([]byte(nil), raw...)), nil
}

func (s *Server) loadTask(tx *gorm.DB, id string, includeDeleted bool) (store.Task, error) {
	// Task detail for normal reads must not expose tombstones; restore and
	// purge opt in explicitly.
	query := tx.Preload("ChecklistItems").Preload("Reminders").
		Preload("Tags", "deleted_at IS NULL").Where("id = ?", id)
	if !includeDeleted {
		query = query.Where("deleted_at IS NULL")
	}
	var task store.Task
	err := query.First(&task).Error
	return task, err
}

func (s *Server) resolveProject(tx *gorm.DB, workspaceID, projectID, projectName string) (string, error) {
	projectID = strings.TrimSpace(projectID)
	if projectID == "" {
		projectID = "inbox"
	}
	var project store.Project
	err := tx.Where("workspace_id = ? AND id = ? AND deleted_at IS NULL", workspaceID, projectID).First(&project).Error
	// Mobile clients may reference a project before its metadata has synced;
	// create it on demand so the task is not lost.
	if errors.Is(err, gorm.ErrRecordNotFound) {
		now := time.Now().UTC()
		name := strings.TrimSpace(projectName)
		if name == "" {
			name = projectID
		}
		project = store.Project{
			ID: projectID, WorkspaceID: workspaceID, Name: name, Color: "#4772FA",
			Version: 1, CreatedAt: now, UpdatedAt: now,
		}
		if err := tx.Create(&project).Error; err != nil {
			return "", err
		}
	} else if err != nil {
		return "", err
	}
	if project.Archived {
		return "", fmt.Errorf("%w: cannot add tasks to an archived project", errInvariant)
	}
	return projectID, nil
}

func (s *Server) validateParent(tx *gorm.DB, workspaceID, taskID string, parentID *string) (*string, error) {
	if parentID == nil || strings.TrimSpace(*parentID) == "" {
		return nil, nil
	}
	value := strings.TrimSpace(*parentID)
	if value == taskID {
		return nil, fmt.Errorf("%w: a task cannot be its own parent", errInvariant)
	}
	visited := map[string]bool{}
	current := value
	// Walk the ancestor chain to reject a cycle before it can make tree
	// traversal or cascade deletes loop forever.
	for current != "" {
		if visited[current] || current == taskID {
			return nil, fmt.Errorf("%w: task parent relationship contains a cycle", errInvariant)
		}
		visited[current] = true
		var parent store.Task
		if err := tx.Where("workspace_id = ? AND id = ? AND deleted_at IS NULL", workspaceID, current).First(&parent).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return nil, fmt.Errorf("%w: parent task not found", errInvariant)
			}
			return nil, err
		}
		if parent.ParentID == nil {
			break
		}
		current = strings.TrimSpace(*parent.ParentID)
	}
	return &value, nil
}

func (s *Server) replaceChecklist(tx *gorm.DB, taskID string, items []checklistInput, now time.Time) error {
	seen := map[string]bool{}
	for _, item := range items {
		id := strings.TrimSpace(item.ID)
		if id == "" {
			continue
		}
		if seen[id] {
			return fmt.Errorf("%w: duplicate checklist id", errInvariant)
		}
		seen[id] = true
	}
	// Checklist and reminders are replaced wholesale: clients send the complete
	// list, and an omitted list means "leave unchanged" at the caller.
	if err := tx.Where("task_id = ?", taskID).Delete(&store.ChecklistItem{}).Error; err != nil {
		return err
	}
	rows := make([]store.ChecklistItem, 0, len(items))
	for index, item := range items {
		title := strings.TrimSpace(item.Title)
		if title == "" {
			continue
		}
		id := strings.TrimSpace(item.ID)
		if id == "" {
			id = newID("check")
		}
		sortOrder := item.SortOrder
		if sortOrder == 0 {
			sortOrder = index
		}
		rows = append(rows, store.ChecklistItem{
			ID: id, TaskID: taskID, Title: title, Completed: item.Completed,
			SortOrder: sortOrder, CreatedAt: now, UpdatedAt: now,
		})
	}
	if len(rows) > 0 {
		return tx.Create(&rows).Error
	}
	return nil
}

func (s *Server) replaceReminders(tx *gorm.DB, taskID string, times, anchors []string, timezone string, now time.Time) error {
	seen := map[string]bool{}
	for _, raw := range times {
		clock, err := parseClock(&raw)
		if err != nil {
			return err
		}
		if clock != nil {
			seen[string(*clock)] = true
		}
	}
	if err := tx.Where("task_id = ?", taskID).Delete(&store.Reminder{}).Error; err != nil {
		return err
	}
	seen = map[string]bool{}
	rows := make([]store.Reminder, 0, len(times))
	if len(anchors) > 0 && len(anchors) != len(times) {
		return fmt.Errorf("reminder anchor count mismatch")
	}
	for i, raw := range times {
		anchor := "scheduled"
		if len(anchors) > 0 {
			anchor = anchors[i]
			if len(anchor) == 0 || len(anchor) > 64 {
				return fmt.Errorf("invalid reminder anchor")
			}
		}
		clock, _ := parseClock(&raw)
		if clock == nil || seen[string(*clock)+"/"+anchor] {
			continue
		}
		seen[string(*clock)+"/"+anchor] = true
		rows = append(rows, store.Reminder{Anchor: anchor,
			ID: newID("reminder"), TaskID: taskID, TriggerTime: *clock,
			Timezone: timezone, SortOrder: len(rows), CreatedAt: now, UpdatedAt: now,
		})
	}
	if len(rows) > 0 {
		return tx.Create(&rows).Error
	}
	return nil
}

// Both CRUD and sync use this transaction. A workspace must never expose a
// muted task to a planner that schedules every wall-clock time by default.
func ensureAlarmSupport(tx *gorm.DB, workspace *store.Workspace, task store.Task) error {
	var rule struct {
		Instances map[string]map[string]json.RawMessage
	}
	if len(task.RepeatJSON) > 0 {
		if err := json.Unmarshal(task.RepeatJSON, &rule); err != nil {
			return errInvalidMutation
		}
	}
	protected := task.ScheduleMuted
	for _, row := range rule.Instances {
		if raw, ok := row["scheduleReminderEnabled"]; ok {
			if string(raw) != "true" && string(raw) != "false" {
				return errInvalidMutation
			}
			protected = true
		}
	}
	if !protected || workspace.RequiresAlarmFlag {
		return nil
	}
	if err := tx.Model(&store.Workspace{}).Where("id = ?", workspace.ID).Update("requires_alarm_flag", true).Error; err != nil {
		return err
	}
	workspace.RequiresAlarmFlag = true
	return nil
}

func (s *Server) createTaskTx(
	tx *gorm.DB, workspace *store.Workspace, payload taskCreate,
	actorID, deviceID, updatedBy string,
) (store.Task, error) {
	now := time.Now().UTC()
	id := strings.TrimSpace(payload.ID)
	if id == "" {
		id = newID("task")
	}
	var existing store.Task
	// IDs are client-supplied for offline creates, so an existing row must never
	// be overwritten by a create.
	if err := tx.Where("id = ?", id).First(&existing).Error; err == nil {
		return store.Task{}, fmt.Errorf("task already exists")
	} else if !errors.Is(err, gorm.ErrRecordNotFound) {
		return store.Task{}, err
	}
	title := strings.TrimSpace(payload.Title)
	if title == "" {
		return store.Task{}, fmt.Errorf("task title must not be blank")
	}
	projectID, err := s.resolveProject(tx, workspace.ID, payload.ProjectID, payload.ProjectName)
	if err != nil {
		return store.Task{}, err
	}
	parentID, err := s.validateParent(tx, workspace.ID, id, payload.ParentID)
	if err != nil {
		return store.Task{}, err
	}
	priority, ok := normalizedPriority(payload.Priority)
	if !ok {
		return store.Task{}, fmt.Errorf("invalid priority")
	}
	status := strings.TrimSpace(payload.Status)
	if status == "" && payload.Completed {
		status = "completed"
	}
	if status == "" {
		status = "open"
	}
	if status != "open" && status != "completed" && status != "cancelled" {
		return store.Task{}, fmt.Errorf("invalid task status")
	}
	dueDate, err := parseDate(payload.DueDate)
	if err != nil {
		return store.Task{}, fmt.Errorf("invalid dueDate")
	}
	dueTime, err := parseClock(payload.DueTime)
	if err != nil {
		return store.Task{}, fmt.Errorf("invalid dueTime")
	}
	endDate, err := parseDate(payload.EndDate)
	if err != nil {
		return store.Task{}, fmt.Errorf("invalid endDate")
	}
	endTime, err := parseClock(payload.EndTime)
	if err != nil {
		return store.Task{}, fmt.Errorf("invalid endTime")
	}
	deadlineDate, err := parseDate(payload.DeadlineDate)
	if err != nil {
		return store.Task{}, fmt.Errorf("invalid deadlineDate")
	}
	if dueDate != nil && endDate != nil && string(*endDate) < string(*dueDate) {
		return store.Task{}, fmt.Errorf("endDate must not be before dueDate")
	}
	if err := validateClockRange(dueDate, dueTime, endDate, endTime); err != nil {
		return store.Task{}, err
	}
	if payload.SortOrder < 0 {
		return store.Task{}, fmt.Errorf("sortOrder must not be negative")
	}
	allDay := dueTime == nil && endTime == nil
	if payload.AllDay != nil {
		allDay = *payload.AllDay
	}
	repeat, err := repeatJSON(payload.Repeat)
	if err != nil {
		return store.Task{}, err
	}
	timezone := strings.TrimSpace(payload.Timezone)
	if timezone == "" {
		timezone = s.Config.TimezoneName
	} else if !validTimezone(timezone) {
		return store.Task{}, fmt.Errorf("invalid timezone")
	}
	createdAt := now
	if payload.CreatedAt != nil {
		if parsed, parseErr := time.Parse(time.RFC3339, strings.TrimSpace(*payload.CreatedAt)); parseErr == nil {
			createdAt = parsed.UTC()
		}
	}
	var completedAt *time.Time
	if status == "completed" {
		if payload.CompletedAt != nil {
			parsed, parseErr := time.Parse(time.RFC3339, *payload.CompletedAt)
			if parseErr == nil {
				completedAt = &parsed
			}
		}
		if completedAt == nil && !payload.unknownCompletion {
			completedAt = &now
		}
	}
	task := store.Task{ScheduleMuted: payload.ScheduleReminderEnabled != nil && !*payload.ScheduleReminderEnabled,
		ID: id, WorkspaceID: workspace.ID, ParentID: parentID, ProjectID: projectID,
		CategoryID:     nullablePointer(payload.CategoryID),
		KanbanColumnID: nullablePointer(payload.KanbanColumnID),
		Title:          title, Note: payload.Note, URL: nullablePointer(payload.URL),
		Priority: priority, Pinned: payload.Pinned, Status: status,
		DueDate: dueDate, DueTime: dueTime, EndDate: endDate, EndTime: endTime, DeadlineDate: deadlineDate,
		Timezone: timezone, AllDay: allDay, SortOrder: payload.SortOrder,
		RepeatJSON: repeat, CompletedAt: completedAt,
		CreatedAt: createdAt, UpdatedAt: now, Version: 1, UpdatedBy: updatedBy,
	}
	if err := ensureAlarmSupport(tx, workspace, task); err != nil {
		return store.Task{}, err
	}
	if err := tx.Create(&task).Error; err != nil {
		return store.Task{}, err
	}
	if err := s.replaceChecklist(tx, task.ID, payload.ChecklistItems, now); err != nil {
		return store.Task{}, err
	}
	if err := s.replaceReminders(tx, task.ID, payload.ReminderTimes, payload.ReminderAnchors, task.Timezone, now); err != nil {
		return store.Task{}, err
	}
	tags, err := s.resolveTags(tx, workspace.ID, projectID, payload.TagIDs, payload.TagNames, payload.Tags)
	if err != nil {
		return store.Task{}, err
	}
	if len(tags) > 0 {
		if err := tx.Model(&task).Association("Tags").Replace(tags); err != nil {
			return store.Task{}, err
		}
	}
	loaded, err := s.loadTask(tx, task.ID, false)
	if err != nil {
		return store.Task{}, err
	}
	if err := s.recordTaskChange(tx, workspace, loaded, "upsert", actorID, deviceID); err != nil {
		return store.Task{}, err
	}
	return loaded, nil
}

func (s *Server) recordTaskChange(tx *gorm.DB, workspace *store.Workspace, task store.Task, operation, actorID, deviceID string) error {
	if err := captureDirectHistory(tx, workspace.ID, task); err != nil {
		return err
	}
	payload, err := json.Marshal(taskMap(task))
	if err != nil {
		return err
	}
	return appendSyncChange(tx, workspace, &store.SyncChange{
		EntityType: "task",
		EntityID:   task.ID, Operation: operation, PayloadJSON: payload,
		EntityVersion: task.Version, ActorID: actorID, DeviceID: deviceID,
	})
}

func taskMap(task store.Task) map[string]any {
	checklist := append([]store.ChecklistItem(nil), task.ChecklistItems...)
	sort.Slice(checklist, func(i, j int) bool {
		if checklist[i].SortOrder != checklist[j].SortOrder {
			return checklist[i].SortOrder < checklist[j].SortOrder
		}
		return checklist[i].ID < checklist[j].ID
	})
	reminders := append([]store.Reminder(nil), task.Reminders...)
	sort.Slice(reminders, func(i, j int) bool {
		if reminders[i].SortOrder != reminders[j].SortOrder {
			return reminders[i].SortOrder < reminders[j].SortOrder
		}
		return reminders[i].ID < reminders[j].ID
	})
	tags := append([]store.Tag(nil), task.Tags...)
	sort.Slice(tags, func(i, j int) bool { return strings.ToLower(tags[i].Name) < strings.ToLower(tags[j].Name) })
	checklistItems := make([]map[string]any, 0, len(checklist))
	for _, item := range checklist {
		checklistItems = append(checklistItems, map[string]any{
			"id": item.ID, "title": item.Title, "completed": item.Completed, "sortOrder": item.SortOrder,
		})
	}
	reminderAnchors := make([]string, 0, len(reminders))
	reminderTimes := make([]string, 0, len(reminders))
	for _, reminder := range reminders {
		reminderTimes = append(reminderTimes, string(reminder.TriggerTime))
		anchor := reminder.Anchor
		if anchor == "" {
			anchor = "scheduled"
		}
		reminderAnchors = append(reminderAnchors, anchor)
	}
	tagIDs := make([]string, 0, len(tags))
	tagNames := make([]string, 0, len(tags))
	for _, tag := range tags {
		tagIDs = append(tagIDs, publicTagID(tag))
		tagNames = append(tagNames, tag.Name)
	}
	var repeat any
	if len(task.RepeatJSON) > 0 && string(task.RepeatJSON) != "null" {
		_ = json.Unmarshal(task.RepeatJSON, &repeat)
	}
	return map[string]any{
		"id": task.ID, "workspaceId": task.WorkspaceID, "parentId": ptrString(task.ParentID),
		"projectId": task.ProjectID, "categoryId": ptrString(task.CategoryID),
		"kanbanColumnId": ptrString(task.KanbanColumnID), "title": task.Title, "note": task.Note,
		"url": ptrString(task.URL), "priority": task.Priority, "pinned": task.Pinned,
		"status": task.Status, "completed": task.Status == "completed",
		"deadlineDate": ptrDate(task.DeadlineDate), "dueDate": ptrDate(task.DueDate), "dueTime": ptrClock(task.DueTime),
		"endDate": ptrDate(task.EndDate), "endTime": ptrClock(task.EndTime),
		"timezone": task.Timezone, "allDay": task.AllDay, "sortOrder": task.SortOrder,
		"completedAt": isoPtr(task.CompletedAt), "createdAt": iso(task.CreatedAt),
		"updatedAt": iso(task.UpdatedAt), "deletedAt": isoPtr(task.DeletedAt),
		"purgedAt": isoPtr(task.PurgedAt), "purgeFinal": task.PurgeFinal, "purgeRevision": task.PurgeRevision,
		"version": task.Version, "updatedBy": task.UpdatedBy, "repeat": repeat,
		"checklistItems": checklistItems, "reminderTimes": reminderTimes, "reminderAnchors": reminderAnchors, "scheduleReminderEnabled": !task.ScheduleMuted,
		"tagIds": tagIDs, "tagNames": tagNames,
	}
}

func (s *Server) createTask(w http.ResponseWriter, r *http.Request) {
	var payload taskCreate
	if !decodeJSON(w, r, &payload) {
		return
	}
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	actor := actorID(r)
	device := deviceID(r)
	var task store.Task
	replayed := false
	err = s.writeInWorkspace(&workspace, func(tx *gorm.DB) error {
		if key := strings.TrimSpace(r.Header.Get("Idempotency-Key")); key != "" {
			// Derive the row ID from the key so a retried create resolves to the
			// same task instead of creating a second one.
			payload.ID = idempotentTaskID(workspace.ID, key)
			existing, findErr := s.loadTask(tx, payload.ID, false)
			if findErr == nil {
				task = existing
				replayed = true
				return nil
			}
			if !errors.Is(findErr, gorm.ErrRecordNotFound) {
				return findErr
			}
		}
		var createErr error
		task, createErr = s.createTaskTx(tx, &workspace, payload, actor, device, actor)
		return createErr
	})
	if err != nil {
		if strings.Contains(err.Error(), "already exists") {
			writeError(w, http.StatusConflict, "CONFLICT", err.Error())
		} else {
			writeValidationOrInvariant(w, err)
		}
		return
	}
	writeJSON(w, http.StatusCreated, map[string]any{
		"task": taskMap(task), "revision": workspace.Revision, "replayed": replayed,
	})
}

func (s *Server) listTasks(w http.ResponseWriter, r *http.Request) {
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	showDeleted := false
	if raw := strings.TrimSpace(r.URL.Query().Get("deleted")); raw != "" {
		parsed, parseErr := strconv.ParseBool(raw)
		if parseErr != nil {
			writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid deleted filter")
			return
		}
		showDeleted = parsed
	}
	query := s.DB.Where("workspace_id = ?", workspace.ID)
	// The recently-deleted view only lists tombstones that can still be
	// restored; purged rows stay hidden from it.
	if showDeleted {
		query = query.Where("deleted_at IS NOT NULL AND purged_at IS NULL")
	} else {
		query = query.Where("deleted_at IS NULL")
	}
	if value := strings.TrimSpace(r.URL.Query().Get("projectId")); value != "" {
		query = query.Where("project_id = ?", value)
	}
	if value := strings.TrimSpace(r.URL.Query().Get("categoryId")); value != "" {
		query = query.Where("category_id = ?", value)
	}
	if value := strings.TrimSpace(r.URL.Query().Get("completed")); value != "" {
		completed, parseErr := strconv.ParseBool(value)
		if parseErr == nil {
			if completed {
				query = query.Where("status = ?", "completed")
			} else {
				query = query.Where("status <> ?", "completed")
			}
		}
	}
	// from/to express an overlap window: a multi-day task matches when any part
	// of its effective span (start or end date) falls inside the range.
	from := strings.TrimSpace(r.URL.Query().Get("from"))
	to := strings.TrimSpace(r.URL.Query().Get("to"))
	if from != "" {
		if _, parseErr := time.Parse("2006-01-02", from); parseErr != nil {
			writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid from date")
			return
		}
		query = query.Where("COALESCE(end_date, due_date) >= ?", from)
	}
	if to != "" {
		if _, parseErr := time.Parse("2006-01-02", to); parseErr != nil {
			writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid to date")
			return
		}
		query = query.Where("COALESCE(due_date, end_date) <= ?", to)
	}
	if needle := strings.TrimSpace(r.URL.Query().Get("q")); needle != "" {
		pattern := "%" + strings.ToLower(needle) + "%"
		query = query.Where("LOWER(title) LIKE ? OR LOWER(note) LIKE ?", pattern, pattern)
	}
	// Clamp the page size so a client cannot force an unbounded scan.
	limit := 200
	if raw := strings.TrimSpace(r.URL.Query().Get("limit")); raw != "" {
		if parsed, parseErr := strconv.Atoi(raw); parseErr == nil && parsed >= 1 && parsed <= 1000 {
			limit = parsed
		}
	}
	var tasks []store.Task
	query = query.Preload("ChecklistItems").Preload("Reminders").
		Preload("Tags", "deleted_at IS NULL")
	if showDeleted {
		query = query.Order("updated_at DESC")
	} else {
		query = query.Order("due_date IS NULL").Order("due_date").Order("due_time IS NULL").Order("due_time").
			Order("created_at DESC")
	}
	err = query.Limit(limit).Find(&tasks).Error
	if err != nil {
		internalError(w, err)
		return
	}
	items := make([]map[string]any, 0, len(tasks))
	for _, task := range tasks {
		items = append(items, taskMap(task))
	}
	writeJSON(w, http.StatusOK, map[string]any{"tasks": items, "revision": workspace.Revision})
}

func (s *Server) taskDetail(w http.ResponseWriter, r *http.Request) {
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	id, err := requiredID(r, "id")
	if err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", err.Error())
		return
	}
	includeDeleted := false
	if raw := strings.TrimSpace(r.URL.Query().Get("includeDeleted")); raw != "" {
		parsed, parseErr := strconv.ParseBool(raw)
		if parseErr != nil {
			writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid includeDeleted filter")
			return
		}
		includeDeleted = parsed
	}
	task, err := s.loadTask(s.DB.Where("workspace_id = ?", workspace.ID), id, includeDeleted)
	if err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			writeError(w, http.StatusNotFound, "NOT_FOUND", "Task not found")
		} else {
			internalError(w, err)
		}
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"task": taskMap(task), "revision": workspace.Revision})
}

func (s *Server) patchTask(w http.ResponseWriter, r *http.Request) {
	raw, ok := decodeRawJSON(w, r)
	if !ok {
		return
	}
	// Decode the body twice: presence records which keys the client actually
	// sent (an explicit null clears a field) while payload decodes the values.
	var presence map[string]json.RawMessage
	if err := json.Unmarshal(raw, &presence); err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Request validation failed")
		return
	}
	var payload taskPatch
	if err := json.Unmarshal(raw, &payload); err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Request validation failed")
		return
	}
	if payload.Version <= 0 {
		writeError(w, http.StatusBadRequest, "VALIDATION", "version is required for task updates")
		return
	}
	id, _ := requiredID(r, "id")
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	var task store.Task
	err = s.writeInWorkspace(&workspace, func(tx *gorm.DB) error {
		existing, loadErr := s.loadTask(tx.Where("workspace_id = ?", workspace.ID), id, false)
		if loadErr != nil {
			return loadErr
		}
		if existing.Version != payload.Version {
			return errVersionConflict
		}
		updated, updateErr := s.updateTaskTx(
			tx, &workspace, existing, payload, presence, actorID(r), deviceID(r), actorID(r),
		)
		task = updated
		return updateErr
	})
	if err != nil {
		switch {
		case errors.Is(err, gorm.ErrRecordNotFound):
			writeError(w, http.StatusNotFound, "NOT_FOUND", "Task not found")
		case errors.Is(err, errVersionConflict):
			writeError(w, http.StatusConflict, "CONFLICT", "Task version is stale")
		default:
			writeValidationOrInvariant(w, err)
		}
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"task": taskMap(task), "revision": workspace.Revision})
}

var errVersionConflict = errors.New("task version is stale")

func hasField(fields map[string]json.RawMessage, key string) bool {
	_, ok := fields[key]
	return ok
}

func isNull(fields map[string]json.RawMessage, key string) bool {
	raw, ok := fields[key]
	return ok && strings.TrimSpace(string(raw)) == "null"
}

func (s *Server) updateTaskTx(
	tx *gorm.DB, workspace *store.Workspace, task store.Task, payload taskPatch,
	fields map[string]json.RawMessage, actorID, deviceID, updatedBy string,
) (store.Task, error) {
	now := time.Now().UTC()
	if hasField(fields, "title") {
		title := ""
		if payload.Title != nil {
			title = strings.TrimSpace(*payload.Title)
		}
		if title == "" {
			return store.Task{}, fmt.Errorf("task title must not be blank")
		}
		task.Title = title
	}
	if hasField(fields, "note") {
		if payload.Note == nil {
			task.Note = ""
		} else {
			task.Note = *payload.Note
		}
	}
	if hasField(fields, "url") {
		task.URL = nullablePointer(payload.URL)
	}
	if hasField(fields, "parentId") {
		parentID, err := s.validateParent(tx, workspace.ID, task.ID, payload.ParentID)
		if err != nil {
			return store.Task{}, err
		}
		task.ParentID = parentID
	}
	if hasField(fields, "projectId") {
		projectID := ""
		if payload.ProjectID != nil {
			projectID = *payload.ProjectID
		}
		projectName := ""
		if payload.ProjectName != nil {
			projectName = *payload.ProjectName
		}
		previous := task.ProjectID
		resolved, err := s.resolveProject(tx, workspace.ID, projectID, projectName)
		if err != nil {
			return store.Task{}, err
		}
		task.ProjectID = resolved
		// Moving a task invalidates its manual order and the old project's board
		// column, unless the same request explicitly chooses a new column.
		if resolved != previous {
			task.SortOrder = 0
			if !hasField(fields, "kanbanColumnId") {
				task.KanbanColumnID = nil
			}
		}
	}
	if hasField(fields, "categoryId") {
		task.CategoryID = nullablePointer(payload.CategoryID)
	}
	if hasField(fields, "kanbanColumnId") {
		task.KanbanColumnID = nullablePointer(payload.KanbanColumnID)
	}
	if hasField(fields, "priority") {
		priority := "none"
		if payload.Priority != nil {
			priority = *payload.Priority
		}
		normalized, ok := normalizedPriority(priority)
		if !ok {
			return store.Task{}, fmt.Errorf("invalid priority")
		}
		task.Priority = normalized
	}
	if hasField(fields, "pinned") && payload.Pinned != nil {
		task.Pinned = *payload.Pinned
	}
	if hasField(fields, "deadlineDate") {
		parsed, err := parseDate(payload.DeadlineDate)
		if err != nil {
			return store.Task{}, fmt.Errorf("invalid deadlineDate")
		}
		task.DeadlineDate = parsed
	}
	if hasField(fields, "dueDate") {
		parsed, err := parseDate(payload.DueDate)
		if err != nil {
			return store.Task{}, fmt.Errorf("invalid dueDate")
		}
		task.DueDate = parsed
	}
	if hasField(fields, "dueTime") {
		parsed, err := parseClock(payload.DueTime)
		if err != nil {
			return store.Task{}, fmt.Errorf("invalid dueTime")
		}
		task.DueTime = parsed
		if !hasField(fields, "allDay") {
			task.AllDay = parsed == nil && task.EndTime == nil
		}
	}
	if hasField(fields, "endDate") {
		parsed, err := parseDate(payload.EndDate)
		if err != nil {
			return store.Task{}, fmt.Errorf("invalid endDate")
		}
		task.EndDate = parsed
	}
	if hasField(fields, "endTime") {
		parsed, err := parseClock(payload.EndTime)
		if err != nil {
			return store.Task{}, fmt.Errorf("invalid endTime")
		}
		task.EndTime = parsed
		if !hasField(fields, "allDay") {
			task.AllDay = task.DueTime == nil && parsed == nil
		}
	}
	if hasField(fields, "timezone") && payload.Timezone != nil && strings.TrimSpace(*payload.Timezone) != "" {
		timezone := strings.TrimSpace(*payload.Timezone)
		if !validTimezone(timezone) {
			return store.Task{}, fmt.Errorf("invalid timezone")
		}
		task.Timezone = timezone
	}
	if hasField(fields, "allDay") && payload.AllDay != nil {
		task.AllDay = *payload.AllDay
	}
	if hasField(fields, "sortOrder") && payload.SortOrder != nil {
		if *payload.SortOrder < 0 {
			return store.Task{}, fmt.Errorf("sortOrder must not be negative")
		}
		task.SortOrder = *payload.SortOrder
	}
	if hasField(fields, "repeat") {
		raw := payload.Repeat
		if !hasField(fields, "deadlineDate") {
			raw = keepLegacyInstanceDeadlines(task.RepeatJSON, raw)
		}
		repeat, err := repeatJSON(raw)
		if err != nil {
			return store.Task{}, err
		}
		task.RepeatJSON = repeat
	}
	if hasField(fields, "status") || hasField(fields, "completed") {
		status := task.Status
		if payload.Status != nil {
			status = *payload.Status
		} else if payload.Completed != nil {
			if *payload.Completed {
				status = "completed"
			} else {
				status = "open"
			}
		}
		if status != "open" && status != "completed" && status != "cancelled" {
			return store.Task{}, fmt.Errorf("invalid task status")
		}
		wasCompleted := task.Status == "completed"
		task.Status = status
		if status == "completed" && !payload.unknownCompletion {
			if payload.CompletedAt != nil && *payload.CompletedAt != "" {
				stamp, err := time.Parse(time.RFC3339, *payload.CompletedAt)
				if err != nil {
					return store.Task{}, fmt.Errorf("invalid completedAt")
				}
				task.CompletedAt = &stamp
			} else if task.CompletedAt == nil && !wasCompleted {
				task.CompletedAt = &now
			}
		} else {
			task.CompletedAt = nil
		}
	}
	if task.DueDate != nil && task.EndDate != nil && string(*task.EndDate) < string(*task.DueDate) {
		return store.Task{}, fmt.Errorf("endDate must not be before dueDate")
	}
	if err := validateClockRange(task.DueDate, task.DueTime, task.EndDate, task.EndTime); err != nil {
		return store.Task{}, err
	}
	task.Version++
	task.UpdatedAt = now
	task.UpdatedBy = updatedBy
	task.DeletedAt = nil
	task.PurgedAt = nil
	if payload.ScheduleReminderEnabled != nil {
		task.ScheduleMuted = !*payload.ScheduleReminderEnabled
	}
	if err := ensureAlarmSupport(tx, workspace, task); err != nil {
		return store.Task{}, err
	}
	updates := map[string]any{"schedule_muted": task.ScheduleMuted,
		"parent_id": task.ParentID, "project_id": task.ProjectID, "category_id": task.CategoryID,
		"kanban_column_id": task.KanbanColumnID, "title": task.Title, "note": task.Note,
		"url": task.URL, "priority": task.Priority, "pinned": task.Pinned, "status": task.Status,
		"deadline_date": task.DeadlineDate, "due_date": task.DueDate, "due_time": task.DueTime, "end_date": task.EndDate,
		"end_time": task.EndTime, "timezone": task.Timezone, "all_day": task.AllDay,
		"sort_order": task.SortOrder, "repeat_json": task.RepeatJSON,
		"completed_at": task.CompletedAt, "updated_at": task.UpdatedAt, "updated_by": task.UpdatedBy,
		"version": task.Version, "deleted_at": nil, "purged_at": nil,
	}
	if err := tx.Model(&store.Task{}).Where("id = ?", task.ID).Updates(updates).Error; err != nil {
		return store.Task{}, err
	}
	if payload.ChecklistItems != nil {
		if err := s.replaceChecklist(tx, task.ID, *payload.ChecklistItems, now); err != nil {
			return store.Task{}, err
		}
	}
	if payload.ReminderTimes != nil {
		if err := s.replaceReminders(tx, task.ID, *payload.ReminderTimes, payload.ReminderAnchors, task.Timezone, now); err != nil {
			return store.Task{}, err
		}
	}
	if payload.TagIDs != nil || payload.TagNames != nil || payload.Tags != nil {
		ids := []string{}
		names := []string{}
		specs := []tagInput{}
		if payload.TagIDs != nil {
			ids = *payload.TagIDs
		} else {
			for _, tag := range task.Tags {
				ids = append(ids, publicTagID(tag))
			}
		}
		if payload.TagNames != nil {
			names = *payload.TagNames
		}
		if payload.Tags != nil {
			specs = *payload.Tags
		}
		tags, err := s.resolveTags(tx, workspace.ID, task.ProjectID, ids, names, specs)
		if err != nil {
			return store.Task{}, err
		}
		if err := tx.Model(&task).Association("Tags").Replace(tags); err != nil {
			return store.Task{}, err
		}
	}
	loaded, err := s.loadTask(tx, task.ID, false)
	if err != nil {
		return store.Task{}, err
	}
	if err := s.recordTaskChange(tx, workspace, loaded, "upsert", actorID, deviceID); err != nil {
		return store.Task{}, err
	}
	return loaded, nil
}

func (s *Server) completeTask(w http.ResponseWriter, r *http.Request) {
	var payload completeRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	if payload.Version <= 0 {
		writeError(w, http.StatusBadRequest, "VALIDATION", "version is required for task updates")
		return
	}
	id, _ := requiredID(r, "id")
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	var task store.Task
	err = s.writeInWorkspace(&workspace, func(tx *gorm.DB) error {
		existing, loadErr := s.loadTask(tx.Where("workspace_id = ?", workspace.ID), id, false)
		if loadErr != nil {
			return loadErr
		}
		if existing.Version != payload.Version {
			return errVersionConflict
		}
		status := "open"
		if payload.Completed {
			status = "completed"
		}
		completion := taskPatch{
			Status: &status, Completed: &payload.Completed, Version: payload.Version,
		}
		fields := map[string]json.RawMessage{
			"status": json.RawMessage(`"` + status + `"`), "completed": json.RawMessage(`true`),
		}
		updated, updateErr := s.updateTaskTx(
			tx, &workspace, existing, completion, fields, actorID(r), deviceID(r), actorID(r),
		)
		task = updated
		return updateErr
	})
	if err != nil {
		if errors.Is(err, errVersionConflict) {
			writeError(w, http.StatusConflict, "CONFLICT", "Task version is stale")
		} else if errors.Is(err, gorm.ErrRecordNotFound) {
			writeError(w, http.StatusNotFound, "NOT_FOUND", "Task not found")
		} else {
			writeValidationOrInvariant(w, err)
		}
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"task": taskMap(task), "revision": workspace.Revision})
}

func (s *Server) moveTask(w http.ResponseWriter, r *http.Request) {
	var payload moveRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	if payload.Version <= 0 {
		writeError(w, http.StatusBadRequest, "VALIDATION", "version is required for task updates")
		return
	}
	id, _ := requiredID(r, "id")
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	var task store.Task
	err = s.writeInWorkspace(&workspace, func(tx *gorm.DB) error {
		existing, loadErr := s.loadTask(tx.Where("workspace_id = ?", workspace.ID), id, false)
		if loadErr != nil {
			return loadErr
		}
		if existing.Version != payload.Version {
			return errVersionConflict
		}
		patch := taskPatch{ProjectID: &payload.ProjectID, Version: payload.Version}
		fields := map[string]json.RawMessage{"projectId": json.RawMessage(strconv.Quote(payload.ProjectID))}
		updated, updateErr := s.updateTaskTx(
			tx, &workspace, existing, patch, fields, actorID(r), deviceID(r), actorID(r),
		)
		task = updated
		return updateErr
	})
	if err != nil {
		if errors.Is(err, errVersionConflict) {
			writeError(w, http.StatusConflict, "CONFLICT", "Task version is stale")
		} else {
			writeValidationOrInvariant(w, err)
		}
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"task": taskMap(task), "revision": workspace.Revision})
}

func (s *Server) deleteTask(w http.ResponseWriter, r *http.Request) {
	id, _ := requiredID(r, "id")
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	expectedVersion := int64(0)
	if raw := strings.TrimSpace(r.URL.Query().Get("version")); raw != "" {
		expectedVersion, _ = strconv.ParseInt(raw, 10, 64)
	}
	err = s.writeInWorkspace(&workspace, func(tx *gorm.DB) error {
		task, loadErr := s.loadTask(tx.Where("workspace_id = ?", workspace.ID), id, false)
		if loadErr != nil {
			return loadErr
		}
		// Version is optional for legacy clients; when supplied it still guards
		// against deleting an edit made on another device.
		if expectedVersion > 0 && expectedVersion != task.Version {
			return errVersionConflict
		}
		now := time.Now().UTC()
		// Soft delete keeps checklist, reminders and parent links intact so
		// restore can bring the task back exactly as it was.
		task.DeletedAt = &now
		task.PurgedAt = nil
		task.UpdatedAt = now
		task.UpdatedBy = actorID(r)
		task.Version++
		if updateErr := tx.Model(&store.Task{}).Where("id = ?", task.ID).Updates(map[string]any{
			"deleted_at": task.DeletedAt, "purged_at": nil, "updated_at": task.UpdatedAt,
			"updated_by": task.UpdatedBy, "version": task.Version,
		}).Error; updateErr != nil {
			return updateErr
		}
		return s.recordTaskChange(tx, &workspace, task, "delete", actorID(r), deviceID(r))
	})
	if err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			writeError(w, http.StatusNotFound, "NOT_FOUND", "Task not found")
		} else if errors.Is(err, errVersionConflict) {
			writeError(w, http.StatusConflict, "CONFLICT", "Task version is stale")
		} else {
			internalError(w, err)
		}
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func newID(prefix string) string {
	return prefix + "_" + strings.ReplaceAll(uuid.NewString(), "-", "")
}

var (
	errTaskPurged     = errors.New("task was permanently deleted")
	errTaskNotDeleted = errors.New("task is not in recently deleted")
)

// restoreTask moves a tombstoned task back into the active list. Replaying a
// successful restore returns the active task without changing its version.
func (s *Server) restoreTask(w http.ResponseWriter, r *http.Request) {
	var payload taskStateRequest
	if !decodeOptionalJSON(w, r, &payload) {
		return
	}
	id, _ := requiredID(r, "id")
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	var task store.Task
	err = s.writeInWorkspace(&workspace, func(tx *gorm.DB) error {
		existing, loadErr := s.loadTask(tx.Where("workspace_id = ?", workspace.ID), id, true)
		if loadErr != nil {
			return loadErr
		}
		if existing.DeletedAt == nil {
			task = existing
			return nil
		}
		if existing.PurgedAt != nil {
			return errTaskPurged
		}
		if payload.Version > 0 && payload.Version != existing.Version {
			return errVersionConflict
		}
		restored, restoreErr := s.restoreTaskTx(tx, &workspace, existing, "", deviceID(r))
		task = restored
		return restoreErr
	})
	if err != nil {
		switch {
		case errors.Is(err, gorm.ErrRecordNotFound):
			writeError(w, http.StatusNotFound, "NOT_FOUND", "Task not found")
		case errors.Is(err, errTaskPurged):
			writeError(w, http.StatusConflict, "TASK_PURGED", "Task was permanently deleted and cannot be restored")
		case errors.Is(err, errVersionConflict):
			writeError(w, http.StatusConflict, "CONFLICT", "Task version is stale")
		default:
			writeValidationOrInvariant(w, err)
		}
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"task": taskMap(task), "revision": workspace.Revision})
}

// purgeTask hides a task from the recently deleted list. Replaying a purge is
// idempotent; active tasks must be soft-deleted first.
func (s *Server) purgeTask(w http.ResponseWriter, r *http.Request) {
	var payload struct {
		Version    int64  `json:"version"`
		PurgeFinal bool   `json:"purgeFinal"`
		MutationID string `json:"mutationId"`
	}
	if !decodeOptionalJSON(w, r, &payload) {
		return
	}
	id, _ := requiredID(r, "id")
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	var task store.Task
	err = s.writeInWorkspace(&workspace, func(tx *gorm.DB) error {
		existing, loadErr := s.loadTask(tx.Where("workspace_id = ?", workspace.ID), id, true)
		if loadErr != nil {
			return loadErr
		}
		var receipt store.MutationReceipt
		if payload.PurgeFinal {
			mid := strings.TrimSpace(payload.MutationID)
			if mid == "" {
				mid = strings.TrimSpace(r.Header.Get("Idempotency-Key"))
			}
			if len(mid) < 8 || payload.Version <= 0 {
				return errInvalidMutation
			}
			rid := "v6:" + digestKey([]byte(workspace.ID+"\x00"+mid))
			intent := digestKey([]byte("final-purge:" + strconv.FormatInt(payload.Version, 10)))
			var old store.MutationReceipt
			if err := tx.Where("workspace_id = ? AND mutation_id IN ?", workspace.ID, []string{rid, mid}).First(&old).Error; err == nil {
				if old.EntityID != id || old.DeleteIntent != intent || !existing.PurgeFinal {
					return errProjectMutationReused
				}
				task = existing
				return nil
			} else if !errors.Is(err, gorm.ErrRecordNotFound) {
				return err
			}
			receipt = store.MutationReceipt{MutationID: rid, WorkspaceID: workspace.ID, DeviceID: deviceID(r), Operation: "delete", EntityID: id, DeleteIntent: intent, CreatedAt: time.Now().UTC()}
		}
		if existing.PurgeFinal || existing.PurgedAt != nil && !payload.PurgeFinal {
			task = existing
			return nil
		}
		if existing.DeletedAt == nil {
			return errTaskNotDeleted
		}
		if payload.Version > 0 && payload.Version != existing.Version {
			return errVersionConflict
		}
		now := time.Now().UTC()
		existing.PurgedAt = &now
		if payload.PurgeFinal {
			existing.PurgeFinal = true
			existing.PurgeRevision = workspace.Revision + 1
		}
		existing.UpdatedAt = now
		existing.UpdatedBy = deviceID(r)
		existing.Version++
		if updateErr := tx.Model(&store.Task{}).Where("id = ?", existing.ID).Updates(map[string]any{
			"purged_at": existing.PurgedAt, "purge_final": existing.PurgeFinal, "purge_revision": existing.PurgeRevision, "updated_at": existing.UpdatedAt,
			"updated_by": existing.UpdatedBy, "version": existing.Version,
		}).Error; updateErr != nil {
			return updateErr
		}
		if changeErr := s.recordTaskChange(tx, &workspace, existing, "delete", actorID(r), deviceID(r)); changeErr != nil {
			return changeErr
		}
		task = existing
		if payload.PurgeFinal {
			receipt.Revision = workspace.Revision
			return tx.Create(&receipt).Error
		}
		return nil
	})
	if err != nil {
		switch {
		case errors.Is(err, errInvalidMutation):
			writeError(w, 400, "VALIDATION", "Final purge requires a version and mutation ID")
		case errors.Is(err, errProjectMutationReused):
			writeError(w, 409, "MUTATION_REUSED", "Invalid mutation replay")
		case errors.Is(err, gorm.ErrRecordNotFound):
			writeError(w, 404, "NOT_FOUND", "Task not found")
		case errors.Is(err, errTaskNotDeleted):
			writeError(w, http.StatusConflict, "TASK_NOT_DELETED", "Only recently deleted tasks can be permanently removed")
		case errors.Is(err, errVersionConflict):
			writeError(w, http.StatusConflict, "CONFLICT", "Task version is stale")
		default:
			writeValidationOrInvariant(w, err)
		}
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"task": taskMap(task), "revision": workspace.Revision})
}

func idempotentTaskID(workspaceID, key string) string {
	// Scope the digest to the workspace so two workspaces can reuse a client
	// key without colliding; 12 bytes keeps IDs short and collision-safe.
	sum := sha256.Sum256([]byte(workspaceID + ":" + key))
	return "task_" + hex.EncodeToString(sum[:12])
}

func actorID(r *http.Request) string {
	// Actor is derived from the route so audit and sync history distinguish
	// assistant writes from direct API writes.
	if strings.Contains(r.URL.Path, "/agent/") {
		return "agent"
	}
	return "api"
}

func deviceID(r *http.Request) string {
	if value := strings.TrimSpace(r.Header.Get("X-Device-Id")); value != "" {
		return value
	}
	return "api"
}
