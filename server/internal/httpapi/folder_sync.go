// Folder documents share organizer receipts and the workspace revision stream.
// A deletion detaches direct children in the same transaction as its tombstone.
// Each affected row needs its own change so offline clients converge on replay.
package httpapi

import (
	"encoding/json"
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
)

const folderCapability = "project-folder-sync"

var errFolderValidation = errors.New("invalid folder")

const taskTimeCapability = "task-time-unknown-v1"

func folderCapable(r *http.Request) bool {
	return supportsCapability(r, folderCapability)
}

func supportsCapability(r *http.Request, capability string) bool {
	for _, header := range r.Header.Values("X-Qinghui-Capabilities") {
		for _, v := range strings.Split(header, ",") {
			if strings.TrimSpace(v) == capability {
				return true
			}
		}
	}
	return false
}

func detachFolderChildren(tx *gorm.DB, workspace *store.Workspace, id, actor, device string, now time.Time) error {
	var children []store.ProjectFolder
	if err := tx.Where("workspace_id=? AND parent_id=? AND deleted_at IS NULL", workspace.ID, id).Order("id").Find(&children).Error; err != nil {
		return err
	}
	for _, child := range children {
		entity, err := loadOrganizer(tx, workspace.ID, "projectFolder", child.ID)
		if err != nil {
			return err
		}
		var data organizerProjectFolder
		if err = json.Unmarshal(entity.Data, &data); err != nil {
			return err
		}
		data.ParentID = nil
		entity.Version++
		entity.ModifiedAt = millis(now)
		entity.Data, err = json.Marshal(data)
		if err != nil {
			return err
		}
		if err = saveOrganizer(tx, workspace.ID, entity, true, now); err != nil {
			return err
		}
		raw, err := json.Marshal(entity)
		if err != nil {
			return err
		}
		if err = appendSyncChange(tx, workspace, &store.SyncChange{EntityType: entity.Kind, EntityID: child.ID, EntityVersion: entity.Version, Operation: "upsert", PayloadJSON: raw, ActorID: actor, DeviceID: device}); err != nil {
			return err
		}
	}
	var projects []store.Project
	if err := tx.Where("workspace_id=? AND folder_id=? AND deleted_at IS NULL", workspace.ID, id).Order("id").Find(&projects).Error; err != nil {
		return err
	}
	for _, p := range projects {
		p.Version++
		p.UpdatedAt = now
		p.FolderID = nil
		if err := tx.Model(&p).UpdateColumns(map[string]any{"folder_id": nil, "updated_at": now, "version": p.Version}).Error; err != nil {
			return err
		}
		raw, err := json.Marshal(projectSnapshot(p))
		if err != nil {
			return err
		}
		if err = appendSyncChange(tx, workspace, &store.SyncChange{EntityType: "project", EntityID: p.ID, EntityVersion: p.Version, Operation: "upsert", PayloadJSON: raw, ActorID: actor, DeviceID: device}); err != nil {
			return err
		}
	}
	return nil
}
