// The latest explicitly synced policy is an independent versioned fact.
// Apply it to previously accepted text and to late uploads. Receipt replay
// never extends a cleared version or rewrites immutable content.
package httpapi

import (
	"encoding/json"
	"time"

	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

const dayMillis = int64(24 * time.Hour / time.Millisecond)

func effectiveHistoryDeadline(p store.HistoryPolicy, created int64, expiry *int64) *int64 {
	if p.EventID == "" || p.Stamp < created || expiry != nil && *expiry <= p.Stamp {
		return expiry
	}
	if p.Days == 0 {
		return nil
	}
	d := created + int64(p.Days)*dayMillis
	return &d
}

func historyPolicy(tx *gorm.DB, ws string) (store.HistoryPolicy, error) {
	var p store.HistoryPolicy
	err := tx.Where("workspace_id=?", ws).Limit(1).Find(&p).Error
	return p, err
}

func applyHistoryPolicy(tx *gorm.DB, ws string, e map[string]any) error {
	prior, err := historyPolicy(tx, ws)
	if err != nil {
		return err
	}
	p := store.HistoryPolicy{WorkspaceID: ws, EventID: e["eventId"].(string), Stamp: int64(e["committedAtUtc"].(float64)), Days: int(e["to"].(float64))}
	if prior.EventID != "" && (p.Stamp < prior.Stamp || p.Stamp == prior.Stamp && (p.Days == 0 || prior.Days > 0 && p.Days >= prior.Days)) {
		return nil
	}
	if err := tx.Clauses(clause.OnConflict{UpdateAll: true}).Create(&p).Error; err != nil {
		return err
	}
	var cursor int64
	for {
		var rows []store.TaskHistoryRow
		if err := tx.Where("workspace_id=? AND kind='text' AND sequence>?", ws, cursor).Order("sequence").Limit(32).Find(&rows).Error; err != nil {
			return err
		}
		if len(rows) == 0 {
			return nil
		}
		for _, row := range rows {
			cursor = row.Sequence
			fact, exists, err := historyGet(tx, ws, "fact", row.Target)
			if err != nil {
				return err
			}
			if !exists {
				continue
			}
			var f struct {
				Stamp int64 `json:"committedAtUtc"`
			}
			if err := json.Unmarshal([]byte(fact.Body), &f); err != nil {
				return err
			}
			end := effectiveHistoryDeadline(p, f.Stamp, row.Expires)
			if end != nil && *end <= time.Now().UnixMilli() {
				if err := clearHistoryText(tx, ws, row.Target); err != nil {
					return err
				}
				continue
			}
			if end == row.Expires || end != nil && row.Expires != nil && *end == *row.Expires {
				continue
			}
			var body map[string]any
			if err := json.Unmarshal([]byte(row.Body), &body); err != nil {
				return err
			}
			body["expires"] = end
			raw, err := json.Marshal(body)
			if err != nil {
				return err
			}
			if err := tx.Model(&store.TaskHistoryRow{}).Where("workspace_id=? AND sequence=?", ws, row.Sequence).
				Updates(map[string]any{"body": string(raw), "expires": end}).Error; err != nil {
				return err
			}
		}
	}
}
