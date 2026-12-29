// Navigation is optional and negotiated separately from task data.
// Only two preference keys are portable. Workspace identity comes from auth.
// Writers cannot replace a newer sequence or fork an already accepted one.
package httpapi

import (
	"bytes"
	"encoding/json"
	"errors"
	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
	"net/http"
	"regexp"
)

const navigationCapability = "navigation-preferences-v1"

var navigationID = regexp.MustCompile("^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")
var navConflict = errors.New("navigation sequence changed")

type navigationEnvelope struct {
	Body   string `json:"body"`
	Digest string `json:"digest"`
}
type navigationData struct {
	Format   string `json:"format"`
	Version  int    `json:"version"`
	Source   string `json:"source"`
	Writer   string `json:"writer"`
	Sequence int64  `json:"sequence"`
	Values   struct {
		Tabs []string `json:"shell.main_tabs"`
		Mode string   `json:"shell.main_tabs_mode"`
	} `json:"values"`
	Clocks map[string]map[string]int64 `json:"clocks"`
}

func (n *navigationData) valid() bool {
	if n.Format != "qinghui.navigation" || n.Version != 1 || !navigationID.MatchString(n.Writer) || n.Sequence < 1 || n.Sequence >= 1<<53 || len(n.Source) != 64 || len(n.Clocks) != 2 {
		return false
	}
	if n.Values.Mode != "more" && n.Values.Mode != "scroll" || len(n.Values.Tabs) == 0 || len(n.Values.Tabs) > 6 {
		return false
	}
	allowed := map[string]bool{"tasks": true, "matrix": true, "mine": true, "calendar": true, "habits": true, "assistant": true}
	for _, tab := range n.Values.Tabs {
		if !allowed[tab] {
			return false
		}
		delete(allowed, tab)
	}
	for _, key := range []string{"shell.main_tabs", "shell.main_tabs_mode"} {
		c := n.Clocks[key]
		if len(c) == 0 || len(c) > 64 || c[n.Writer] > n.Sequence {
			return false
		}
		for id, v := range c {
			if !navigationID.MatchString(id) || v < 1 || v >= 1<<53 {
				return false
			}
		}
	}
	return true
}
func (s *Server) navigation(w http.ResponseWriter, r *http.Request) {
	if !supportsCapability(r, navigationCapability) {
		writeError(w, 403, "NAV_CAPABILITY", "Navigation not negotiated")
		return
	}
	ws, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	userID := principalFromContext(r.Context()).User.ID
	if r.PathValue("action") == "pull" {
		var rows []store.NavigationHead
		if e := s.DB.Where("workspace_id=? AND user_id=?", ws.ID, userID).Order("writer").Find(&rows).Error; e != nil {
			internalError(w, e)
			return
		}
		heads := make([]navigationEnvelope, 0, len(rows))
		for _, row := range rows {
			heads = append(heads, navigationEnvelope{string(row.Body), row.Digest})
		}
		writeJSON(w, 200, map[string]any{"heads": heads})
		return
	}
	if r.PathValue("action") != "push" {
		writeError(w, 404, "NAV_ACTION", "Unknown action")
		return
	}
	var env navigationEnvelope
	if !decodeJSON(w, r, &env) {
		return
	}
	var head navigationData
	data := []byte(env.Body)
	decoder := json.NewDecoder(bytes.NewReader(data))
	decoder.DisallowUnknownFields()
	if len(data) > 32768 || digestKey(data) != env.Digest || !json.Valid(data) || decoder.Decode(&head) != nil || !head.valid() {
		writeError(w, 422, "NAV_INVALID", "Invalid navigation preferences")
		return
	}
	err = s.writeInWorkspace(&ws, func(tx *gorm.DB) error {
		var old store.NavigationHead
		find := tx.Where("workspace_id=? AND user_id=? AND writer=?", ws.ID, userID, head.Writer).First(&old).Error
		if errors.Is(find, gorm.ErrRecordNotFound) {
			var total int64
			if e := tx.Model(&store.NavigationHead{}).Where("workspace_id=? AND user_id=?", ws.ID, userID).Count(&total).Error; e != nil {
				return e
			}
			if head.Sequence != 1 || total >= 64 {
				return navConflict
			}
		} else if find != nil {
			return find
		} else if head.Sequence == old.Sequence && old.Digest == env.Digest {
			return nil
		} else if head.Sequence != old.Sequence+1 {
			return navConflict
		}
		return tx.Save(&store.NavigationHead{WorkspaceID: ws.ID, UserID: userID, Writer: head.Writer, Sequence: head.Sequence, Digest: env.Digest, Body: data}).Error
	})
	if errors.Is(err, navConflict) {
		writeError(w, 409, "NAV_CHANGED", "Compare navigation again")
		return
	}
	if err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, 200, env)
}
