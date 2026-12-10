package httpapi

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"net/http"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
)

type projectWriteRequest struct {
	ID          string  `json:"id"`
	Name        string  `json:"name"`
	Color       *string `json:"color"`
	Archived    *bool   `json:"archived"`
	MutationID  string  `json:"mutationId"`
	BaseVersion *int64  `json:"baseVersion"`
	UpdatedAt   int64   `json:"updatedAt"`
	UpdatedBy   string  `json:"updatedBy"`
}

type projectNameSnapshot struct {
	ID         string `json:"id"`
	Name       string `json:"name"`
	Color      string `json:"color"`
	Archived   bool   `json:"archived"`
	Version    int64  `json:"version"`
	ModifiedAt int64  `json:"modifiedAt"`
}

type projectWriteResult struct {
	Revision int64               `json:"revision"`
	Project  projectNameSnapshot `json:"project"`
}

var errProjectMutationReused = errors.New("project mutation already used for another edit")

func validProjectText(value string, maxChars int) bool {
	return value != "" && utf8.RuneCountInString(value) <= maxChars && strings.IndexFunc(value, unicode.IsControl) < 0
}

func projectSnapshot(project store.Project) projectNameSnapshot {
	return projectNameSnapshot{
		ID: project.ID, Name: project.Name, Color: project.Color, Archived: project.Archived,
		Version: project.Version, ModifiedAt: millis(project.UpdatedAt),
	}
}

func readProjectWrite(w http.ResponseWriter, r *http.Request) (projectWriteRequest, bool) {
	var cmd projectWriteRequest
	raw, ok := decodeRawJSON(w, r)
	if !ok {
		return cmd, false
	}
	decoder := json.NewDecoder(bytes.NewReader(raw))
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(&cmd); err != nil || cmd.BaseVersion == nil || cmd.UpdatedAt <= 0 {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Provide a project edit, baseVersion and updatedAt")
		return cmd, false
	}
	cmd.ID = strings.TrimSpace(cmd.ID)
	if r.Method == http.MethodPatch {
		id := strings.TrimSpace(r.PathValue("id"))
		if (cmd.ID != "" && cmd.ID != id) || *cmd.BaseVersion < 1 {
			writeError(w, http.StatusBadRequest, "VALIDATION", "Use the path ID and the current project version")
			return cmd, false
		}
		cmd.ID = id
	} else if *cmd.BaseVersion != 0 {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Creating a project requires baseVersion 0")
		return cmd, false
	}
	cmd.Name = strings.TrimSpace(cmd.Name)
	if cmd.Color != nil {
		value := strings.TrimSpace(*cmd.Color)
		cmd.Color = &value
		if !organizerColorPattern.MatchString(value) {
			writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid project color")
			return cmd, false
		}
	}
	cmd.MutationID = strings.TrimSpace(cmd.MutationID)
	// Project IDs become part of (workspace_id, id) keys and URLs; reject path
	// separators and traversal segments before they reach the database.
	if !validProjectText(cmd.ID, 64) || strings.Contains(cmd.ID, "/") || cmd.ID == "." || cmd.ID == ".." {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid project ID")
		return cmd, false
	}
	if !validProjectText(cmd.Name, 120) {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid project name")
		return cmd, false
	}
	if len(cmd.MutationID) < 8 || len(cmd.MutationID) > 128 || strings.IndexFunc(cmd.MutationID, unicode.IsControl) >= 0 {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid mutationId")
		return cmd, false
	}
	if strings.EqualFold(cmd.ID, "inbox") {
		writeError(w, http.StatusBadRequest, "INVARIANT", "Inbox is a system project")
		return cmd, false
	}
	deviceID, err := resolveSyncDeviceID(cmd.UpdatedBy, r.Header.Get("X-Device-Id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid device ID")
		return cmd, false
	}
	cmd.UpdatedBy = deviceID
	return cmd, true
}

func (s *Server) writeProject(w http.ResponseWriter, r *http.Request) {
	cmd, ok := readProjectWrite(w, r)
	if !ok {
		return
	}
	principal := principalFromContext(r.Context())
	var result projectWriteResult
	err := s.DB.Transaction(func(tx *gorm.DB) error {
		var err error
		result, err = applyProjectWrite(tx, principal.Workspace.ID, principal.User.ID, cmd)
		return err
	})
	switch {
	case errors.Is(err, errProjectMutationReused):
		writeError(w, http.StatusConflict, "MUTATION_REUSED", "Use a new mutationId for a different edit")
	case errors.Is(err, errVersionConflict):
		writeJSON(w, http.StatusConflict, map[string]any{
			"error":    map[string]string{"code": "CONFLICT", "message": "Project version is stale"},
			"revision": result.Revision, "project": result.Project,
		})
	case err != nil:
		internalError(w, err)
	default:
		status := http.StatusOK
		if r.Method == http.MethodPost {
			status = http.StatusCreated
		}
		writeJSON(w, status, result)
	}
}

func applyProjectWrite(tx *gorm.DB, workspaceID, actor string, cmd projectWriteRequest) (projectWriteResult, error) {
	var result projectWriteResult
	workspace, err := lockWorkspace(tx, workspaceID)
	if err != nil {
		return result, err
	}

	// A fixed lowercase digest preserves case-sensitive mutation IDs on both supported databases.
	digest := sha256.Sum256([]byte(cmd.MutationID))
	key := hex.EncodeToString(digest[:])
	var receipt store.ProjectWriteReceipt
	err = tx.Take(&receipt, "workspace_id = ? AND mutation_key = ?", workspaceID, key).Error
	if err == nil {
		// A receipt is only replayable for the same edit; a reused key with new
		// fields must fail instead of silently returning the old project.
		if receipt.ProjectID != cmd.ID || receipt.Name != cmd.Name || receipt.BaseVersion != *cmd.BaseVersion ||
			(cmd.Color != nil && receipt.Color != *cmd.Color) ||
			(cmd.Archived != nil && receipt.Archived != *cmd.Archived) {
			return result, errProjectMutationReused
		}
		result.Revision = receipt.Revision
		color := receipt.Color
		archived := receipt.Archived
		if color == "" {
			var current store.Project
			err := tx.Select("color", "archived").Where("workspace_id = ? AND id = ?", workspaceID, receipt.ProjectID).
				Take(&current).Error
			if err == nil {
				color = current.Color
				archived = current.Archived
			}
		}
		if color == "" {
			color = "#4772FA"
		}
		result.Project = projectNameSnapshot{
			ID: receipt.ProjectID, Name: receipt.Name, Color: color, Archived: archived,
			Version: receipt.Version, ModifiedAt: receipt.ModifiedAt,
		}
		return result, nil
	}
	if !errors.Is(err, gorm.ErrRecordNotFound) {
		return result, err
	}
	result, err = persistProjectName(tx, &workspace, actor, cmd)
	if err != nil {
		return result, err
	}
	receipt = store.ProjectWriteReceipt{
		WorkspaceID: workspaceID, MutationKey: key, ProjectID: result.Project.ID, Name: result.Project.Name,
		Color: result.Project.Color, Archived: result.Project.Archived,
		BaseVersion: *cmd.BaseVersion, ClientUpdatedAt: cmd.UpdatedAt,
		Version: result.Project.Version, ModifiedAt: result.Project.ModifiedAt, Revision: result.Revision,
	}
	return result, tx.Create(&receipt).Error
}

func persistProjectName(tx *gorm.DB, workspace *store.Workspace, actor string, cmd projectWriteRequest) (projectWriteResult, error) {
	result := projectWriteResult{Revision: workspace.Revision}
	var project store.Project
	err := tx.Take(&project, "workspace_id = ? AND id = ?", workspace.ID, cmd.ID).Error
	missing := errors.Is(err, gorm.ErrRecordNotFound)
	if err != nil && !missing {
		return result, err
	}
	if (missing && *cmd.BaseVersion != 0) || (!missing && (project.DeletedAt != nil || project.ID != cmd.ID)) {
		// Create requires baseVersion 0; update of a missing/tombstoned project
		// reports not-found rather than recreating it.
		return result, gorm.ErrRecordNotFound
	}
	if !missing {
		result.Project = projectSnapshot(project)
		if *cmd.BaseVersion != project.Version {
			return result, errVersionConflict
		}
	}
	color := "#4772FA"
	archived := false
	if !missing {
		color = project.Color
		if color == "" {
			color = "#4772FA"
		}
		archived = project.Archived
	}
	if cmd.Color != nil {
		color = *cmd.Color
	}
	if cmd.Archived != nil {
		archived = *cmd.Archived
	}
	if !missing && cmd.Name == project.Name && color == project.Color && archived == project.Archived {
		// Identical content is a no-op: no version bump and no sync change, so
		// retries and redundant saves do not spam other devices.
		return result, nil
	}
	now := time.Now().UTC().Truncate(time.Millisecond)
	if missing {
		project = store.Project{
			WorkspaceID: workspace.ID, ID: cmd.ID, Name: cmd.Name, Color: color, Archived: archived,
			Version: 1, CreatedAt: now, UpdatedAt: now,
		}
		err = tx.Create(&project).Error
	} else {
		project.Name = cmd.Name
		project.Color = color
		project.Archived = archived
		project.Version++
		project.UpdatedAt = now
		err = tx.Model(&project).UpdateColumns(map[string]any{
			"name": project.Name, "color": project.Color, "archived": project.Archived,
			"version": project.Version, "updated_at": now,
		}).Error
	}
	if err != nil {
		return result, err
	}
	result.Project = projectSnapshot(project)
	payload, err := json.Marshal(result.Project)
	if err != nil {
		return result, err
	}
	err = appendSyncChange(tx, workspace, &store.SyncChange{
		EntityType: "project", EntityID: project.ID, Operation: "upsert", EntityVersion: project.Version,
		PayloadJSON: payload, ActorID: actor, DeviceID: cmd.UpdatedBy,
	})
	result.Revision = workspace.Revision
	return result, err
}
