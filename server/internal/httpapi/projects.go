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
	"gorm.io/gorm/clause"
)

type projectWriteRequest struct {
	ID          string `json:"id"`
	Name        string `json:"name"`
	MutationID  string `json:"mutationId"`
	BaseVersion *int64 `json:"baseVersion"`
	UpdatedAt   int64  `json:"updatedAt"`
	UpdatedBy   string `json:"updatedBy"`
}

type projectNameSnapshot struct {
	ID         string `json:"id"`
	Name       string `json:"name"`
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
		ID: project.ID, Name: project.Name, Version: project.Version, ModifiedAt: millis(project.UpdatedAt),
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
	cmd.MutationID = strings.TrimSpace(cmd.MutationID)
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
	var workspace store.Workspace
	if tx.Dialector.Name() == "sqlite" {
		// SQLite lacks SELECT FOR UPDATE. Obtain its writer lock before reading the receipt.
		if err := tx.Model(&store.Workspace{}).Where("id = ?", workspaceID).
			UpdateColumn("revision", gorm.Expr("revision")).Error; err != nil {
			return result, err
		}
	}
	if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Select("id", "revision").
		Take(&workspace, "id = ?", workspaceID).Error; err != nil {
		return result, err
	}

	// A fixed lowercase digest preserves case-sensitive mutation IDs on both supported databases.
	digest := sha256.Sum256([]byte(cmd.MutationID))
	key := hex.EncodeToString(digest[:])
	var receipt store.ProjectWriteReceipt
	err := tx.Take(&receipt, "workspace_id = ? AND mutation_key = ?", workspaceID, key).Error
	if err == nil {
		if receipt.ProjectID != cmd.ID || receipt.Name != cmd.Name || receipt.BaseVersion != *cmd.BaseVersion {
			return result, errProjectMutationReused
		}
		result.Revision = receipt.Revision
		result.Project = projectNameSnapshot{ID: receipt.ProjectID, Name: receipt.Name, Version: receipt.Version, ModifiedAt: receipt.ModifiedAt}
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
		return result, gorm.ErrRecordNotFound
	}
	if !missing {
		result.Project = projectSnapshot(project)
		if *cmd.BaseVersion != project.Version {
			return result, errVersionConflict
		}
		if cmd.Name == project.Name {
			return result, nil
		}
	}
	now := time.Now().UTC().Truncate(time.Millisecond)
	if missing {
		project = store.Project{
			WorkspaceID: workspace.ID, ID: cmd.ID, Name: cmd.Name, Version: 1, CreatedAt: now, UpdatedAt: now,
		}
		err = tx.Create(&project).Error
	} else {
		project.Name = cmd.Name
		project.Version++
		project.UpdatedAt = now
		err = tx.Model(&project).UpdateColumns(map[string]any{
			"name": project.Name, "version": project.Version, "updated_at": now,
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
