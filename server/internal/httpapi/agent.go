package httpapi

import (
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/qinghui/tasks-server/internal/quickadd"
	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
)

// agentCommand backs `qinghui task add "<text>"` and the mobile assistant. The
// response shape (command, confirmation, task, parsed, replayed, warnings) and
// its behavior on dryRun/idempotencyKey are an agent contract shared with the
// CLI and tool schemas; keep them stable.
func (s *Server) agentCommand(w http.ResponseWriter, r *http.Request) {
	var payload agentRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	payload.Text = strings.TrimSpace(payload.Text)
	if payload.Text == "" {
		writeError(w, http.StatusBadRequest, "VALIDATION", "text must not be empty")
		return
	}
	timezone := strings.TrimSpace(payload.Timezone)
	if timezone == "" {
		timezone = s.Config.TimezoneName
	}
	parsed, err := quickadd.Parse(payload.Text, timezone, time.Now())
	if err != nil {
		writeValidationOrInvariant(w, err)
		return
	}
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	projectID := "inbox"
	if parsed.ProjectName != "" {
		// A name that does not resolve is not an error; the task still lands in
		// the inbox so a natural-language add never silently disappears.
		var project store.Project
		if err := s.DB.Where(
			"workspace_id = ? AND deleted_at IS NULL AND (id = ? OR name = ?)",
			workspace.ID, parsed.ProjectName, parsed.ProjectName,
		).First(&project).Error; err == nil {
			projectID = project.ID
		}
	}
	parsedMap := map[string]any{
		"title": parsed.Title, "dueDate": nullableValue(parsed.DueDate),
		"dueTime": nullableValue(parsed.DueTime), "reminderTime": nullableValue(parsed.ReminderTime),
		"priority": parsed.Priority, "tagNames": parsed.TagNames, "projectName": nullableValue(parsed.ProjectName),
	}
	if payload.DryRun {
		// Dry run parses but never writes; the CLI uses it to preview an add.
		writeJSON(w, http.StatusOK, map[string]any{
			"command": "create_task", "confirmation": parsed.Confirmation(),
			"task": nil, "parsed": parsedMap,
		})
		return
	}
	create := taskCreate{Title: parsed.Title, ProjectID: projectID, Priority: parsed.Priority}
	if parsed.DueDate != "" {
		create.DueDate = &parsed.DueDate
	}
	if parsed.DueTime != "" {
		create.DueTime = &parsed.DueTime
	}
	if parsed.ReminderTime != "" {
		create.ReminderTimes = []string{parsed.ReminderTime}
	}
	create.TagNames = parsed.TagNames
	var task store.Task
	replayed := false
	err = s.writeInWorkspace(&workspace, func(tx *gorm.DB) error {
		if payload.IdempotencyKey != "" {
			create.ID = idempotentTaskID(workspace.ID, payload.IdempotencyKey)
			// includeDeleted=true so retrying an add after the task was deleted
			// still reports the original result instead of creating a twin.
			existing, loadErr := s.loadTask(tx, create.ID, true)
			if loadErr == nil {
				task = existing
				replayed = true
				return nil
			}
			if !errors.Is(loadErr, gorm.ErrRecordNotFound) {
				return loadErr
			}
		}
		created, createErr := s.createTaskTx(tx, &workspace, create, "agent", deviceID(r), "agent")
		task = created
		return createErr
	})
	if err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", err.Error())
		return
	}
	confirmation := "已创建：" + parsed.Confirmation()
	if replayed {
		confirmation = "已存在：" + task.Title
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"command": "create_task", "confirmation": confirmation,
		"task": taskMap(task), "parsed": parsedMap, "replayed": replayed,
		"warnings": []string{},
	})
}

func nullableValue(value string) any {
	if value == "" {
		return nil
	}
	return value
}
