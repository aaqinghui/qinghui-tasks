// History bytes that would overflow a task push are staged in bounded parts.
// The final push binds the workspace, mutation and digest, and consumes the
// complete set in its transaction. A partial stage never enters pull results.
package httpapi

import (
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
	"net/http"
	"time"
)

type historyStagePart struct {
	MutationID string `json:"mutationId"`
	Digest     string `json:"digest"`
	Index      int    `json:"index"`
	Count      int    `json:"count"`
	Data       string `json:"data"`
}

func (s *Server) stageHistory(w http.ResponseWriter, r *http.Request) {
	var part historyStagePart
	if !decodeJSON(w, r, &part) {
		return
	}
	ws, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	digest, hashErr := hex.DecodeString(part.Digest)
	data, dataErr := base64.StdEncoding.DecodeString(part.Data)
	if !historyCapable(r, historyCapability) || historyID(part.MutationID) == "" || hashErr != nil || len(digest) != 32 ||
		dataErr != nil || len(data) == 0 || len(data) > 512*1024 || part.Index < 0 || part.Index >= part.Count || part.Count > 32 {
		writeError(w, 400, "HISTORY_STAGE", "Invalid history segment")
		return
	}
	err = s.writeInWorkspace(&ws, func(tx *gorm.DB) error {
		if err := tx.Where("workspace_id=? AND created_at<?", ws.ID, time.Now().UTC().Add(-24*time.Hour)).Delete(&store.HistorySegment{}).Error; err != nil {
			return err
		}
		pk := historyStageKey(ws.ID, part.MutationID, part.Digest)
		var old store.HistorySegment
		q := tx.Where("batch_id=? AND position=?", pk, part.Index).Limit(1).Find(&old)
		if q.Error != nil {
			return q.Error
		}
		if q.RowsAffected != 0 {
			if old.Payload != part.Data || old.Parts != part.Count {
				return errHistoryConflict
			}
			return nil
		}
		return tx.Create(&store.HistorySegment{WorkspaceID: ws.ID, BatchID: pk, Position: part.Index, Parts: part.Count, Payload: part.Data, CreatedAt: time.Now().UTC()}).Error
	})
	if err == errHistoryConflict {
		writeError(w, 409, "HISTORY_CONFLICT", "History segment differs")
		return
	}
	if err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, 200, map[string]any{"accepted": true})
}

func historyStageKey(workspace, mutation, digest string) string {
	return digestKey([]byte(workspace + "\x00" + mutation + "\x00" + digest))
}

func consumeStage(tx *gorm.DB, workspace, mutation, digest string) ([]map[string]any, error) {
	key := historyStageKey(workspace, mutation, digest)
	var rows []store.HistorySegment
	if err := tx.Where("workspace_id=? AND batch_id=?", workspace, key).Order("position").Find(&rows).Error; err != nil {
		return nil, err
	}
	if len(rows) == 0 || len(rows) != rows[0].Parts {
		return nil, errHistoryConflict
	}
	var raw []byte
	for i, p := range rows {
		b, err := base64.StdEncoding.DecodeString(p.Payload)
		if err != nil || i != p.Position || len(rows) != p.Parts {
			return nil, errHistoryConflict
		}
		raw = append(raw, b...)
	}
	var events []map[string]any
	if digestKey(raw) != digest || json.Unmarshal(raw, &events) != nil || len(events) == 0 {
		return nil, errHistoryConflict
	}
	return events, tx.Where("workspace_id=? AND batch_id=?", workspace, key).Delete(&store.HistorySegment{}).Error
}
