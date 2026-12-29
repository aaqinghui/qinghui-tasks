// Matrix preferences belong to a single authenticated user and workspace.
// Keep their monotonic version and receipts separate from shared task changes.
// Replays return the original accepted content even after a later edit.
package httpapi

import (
	"encoding/json"
	"errors"
	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
	"net/http"
	"strconv"
)

const matrixCapability = "matrix-rules-v1"

type matrixReply struct {
	Version  int64           `json:"version"`
	Document json.RawMessage `json:"document"`
}
type matrixRequest struct {
	BaseVersion *int64          `json:"baseVersion"`
	MutationID  string          `json:"mutationId"`
	Document    json.RawMessage `json:"document"`
}

func readMatrix(db *gorm.DB, workspace, user string) (matrixReply, error) {
	var row store.PersonalMatrix
	err := db.Take(&row, "workspace_id = ? AND user_id = ?", workspace, user).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return matrixReply{}, nil
	}
	if err != nil {
		return matrixReply{}, err
	}
	return matrixReply{row.Version, json.RawMessage(row.Document)}, nil
}

func (s *Server) matrixRules(w http.ResponseWriter, r *http.Request) {
	principal := principalFromContext(r.Context())
	workspace, user := principal.Workspace.ID, principal.User.ID
	w.Header().Set("Cache-Control", "private, no-store")
	if r.Method == "GET" {
		reply, err := readMatrix(s.DB, workspace, user)
		if err != nil {
			internalError(w, err)
			return
		}
		writeJSON(w, 200, reply)
		return
	}
	raw, ok := decodeRawJSON(w, r)
	if !ok {
		return
	}
	var cmd matrixRequest
	if strictJSON(raw, &cmd) != nil || cmd.BaseVersion == nil || *cmd.BaseVersion < 0 || len(cmd.MutationID) < 8 || !ruleText(cmd.MutationID, 128) {
		writeError(w, 400, "VALIDATION", "Invalid matrix request")
		return
	}
	data, ok := normalizeMatrix(cmd.Document)
	if !ok {
		writeError(w, 400, "VALIDATION", "Invalid matrix document")
		return
	}
	key := digestKey([]byte(cmd.MutationID))
	intent := digestKey(append([]byte(strconv.FormatInt(*cmd.BaseVersion, 10)+":"), data...))
	var reply matrixReply
	err := s.DB.Transaction(func(tx *gorm.DB) error {
		if _, err := lockWorkspace(tx, workspace); err != nil {
			return err
		}
		var receipt store.MatrixReceipt
		err := tx.Take(&receipt, "workspace_id=? AND user_id=? AND mutation_key=?", workspace, user, key).Error
		if err == nil {
			if receipt.IntentHash != intent {
				return errProjectMutationReused
			}
			reply = matrixReply{receipt.Version, data}
			return nil
		}
		if !errors.Is(err, gorm.ErrRecordNotFound) {
			return err
		}
		reply, err = readMatrix(tx, workspace, user)
		if err != nil {
			return err
		}
		if reply.Version != *cmd.BaseVersion {
			return errVersionConflict
		}
		reply = matrixReply{reply.Version + 1, data}
		if err := tx.Save(&store.PersonalMatrix{WorkspaceID: workspace, UserID: user, Version: reply.Version, Document: string(data)}).Error; err != nil {
			return err
		}
		return tx.Create(&store.MatrixReceipt{WorkspaceID: workspace, UserID: user, MutationKey: key, IntentHash: intent, Version: reply.Version}).Error
	})
	switch {
	case errors.Is(err, errVersionConflict):
		writeJSON(w, 409, map[string]any{"error": map[string]string{"code": "CONFLICT", "message": "Matrix changed"}, "current": reply})
	case errors.Is(err, errProjectMutationReused):
		writeError(w, 409, "MUTATION_REUSED", "Matrix operation changed")
	case err != nil:
		internalError(w, err)
	default:
		writeJSON(w, 200, reply)
	}
}
