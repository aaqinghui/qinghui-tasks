// One opt-in preference independent of task revisions and account displayName.
// The request principal owns the row. Never trust an owner sent in JSON.
// A reset is a versioned empty string, distinct from a missing preference.
package httpapi

import (
	"encoding/json"
	"errors"
	"net/http"
	"strings"
	"unicode"

	"github.com/google/uuid"
	"github.com/qinghui/tasks-server/internal/store"
	"github.com/rivo/uniseg"
	"gorm.io/gorm"
)

const profileCapability = "profile-nickname-v1"

var errProfileConflict = errors.New("profile changed")

func profileAllowed(w http.ResponseWriter, r *http.Request) bool {
	if !supportsCapability(r, profileCapability) {
		writeError(w, 403, "PROFILE_CAPABILITY", "Profile not negotiated")
		return false
	}
	return true
}

func currentProfile(db *gorm.DB, ws, user string) (store.ProfileChange, error) {
	var row store.ProfileChange
	err := db.Where("workspace_id=? AND user_id=?", ws, user).Order("revision DESC").Limit(1).Find(&row).Error
	return row, err
}

func (s *Server) pullProfile(w http.ResponseWriter, r *http.Request) {
	if !profileAllowed(w, r) {
		return
	}
	p := principalFromContext(r.Context())
	row, err := currentProfile(s.DB, p.Workspace.ID, p.User.ID)
	if err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, 200, map[string]any{"schema": 1, "id": row.OperationID, "version": row.Revision, "value": row.Nickname})
}

func validNickname(value string) bool {
	return len(value) <= 1024 && uniseg.GraphemeClusterCount(value) <= 32 &&
		strings.TrimSpace(value) == value && strings.IndexFunc(value, unicode.IsControl) < 0 &&
		!strings.ContainsAny(value, "\u2028\u2029")
}

func (s *Server) pushProfile(w http.ResponseWriter, r *http.Request) {
	if !profileAllowed(w, r) {
		return
	}
	var in struct {
		Schema int     `json:"schema"`
		ID     string  `json:"id"`
		Base   *int64  `json:"base"`
		Value  *string `json:"value"`
	}
	if !decodeJSON(w, r, &in) {
		return
	}
	id, err := uuid.Parse(in.ID)
	if err != nil || id.String() != in.ID || in.Schema != 1 || in.Base == nil || *in.Base < 0 || in.Value == nil || !validNickname(*in.Value) {
		writeError(w, 422, "INVALID_PROFILE", "Invalid nickname change")
		return
	}
	ws, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	user := principalFromContext(r.Context()).User.ID
	body, _ := json.Marshal(in)
	digest := digestKey(body)
	var revision int64
	err = s.writeInWorkspace(&ws, func(tx *gorm.DB) error {
		var receipt store.ProfileChange
		e := tx.Where("workspace_id=? AND user_id=? AND operation_id=?", ws.ID, user, in.ID).First(&receipt).Error
		if e == nil {
			if receipt.Digest != digest {
				return errProfileConflict
			}
			revision = receipt.Revision
			return nil
		}
		if !errors.Is(e, gorm.ErrRecordNotFound) {
			return e
		}
		latest, e := currentProfile(tx, ws.ID, user)
		if e != nil {
			return e
		}
		if latest.Revision != *in.Base {
			return errProfileConflict
		}
		if latest.Revision > 0 {
			if e = tx.Model(&latest).Update("nickname", "").Error; e != nil {
				return e
			}
		}
		revision = latest.Revision + 1
		return tx.Create(&store.ProfileChange{WorkspaceID: ws.ID, UserID: user, OperationID: in.ID, Revision: revision, Digest: digest, Nickname: *in.Value}).Error
	})
	if errors.Is(err, errProfileConflict) {
		writeJSON(w, 409, map[string]any{"conflict": true})
		return
	}
	if err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, 200, map[string]any{"schema": 1, "id": in.ID, "version": revision})
}
