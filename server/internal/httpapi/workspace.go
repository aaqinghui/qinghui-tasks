package httpapi

import (
	"context"
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/qinghui/tasks-server/internal/config"
	"github.com/qinghui/tasks-server/internal/external"
	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// EnsureWorkspace is called once at startup. It creates the configured default
// workspace with its inbox, starter categories and board columns, then promotes
// an instance admin if none exists. Both steps are idempotent.
func EnsureWorkspace(db *gorm.DB, cfg config.Config, manager *external.Manager) error {
	server := &Server{DB: db, Config: cfg, External: manager, auth: newAuthState()}
	if err := server.ensureWorkspace(); err != nil {
		return err
	}
	return server.ensureInstanceAdmin()
}

func (s *Server) ensureInstanceAdmin() error {
	return s.DB.Transaction(func(tx *gorm.DB) error {
		var count int64
		if err := tx.Model(&store.User{}).
			Where("instance_role = ?", store.InstanceRoleAdmin).
			Count(&count).Error; err != nil {
			return err
		}
		if count > 0 {
			return nil
		}
		var user store.User
		var workspace store.Workspace
		if err := tx.Where("id = ?", s.Config.WorkspaceID).First(&workspace).Error; err == nil &&
			workspace.OwnerUserID != nil {
			// Prefer the configured workspace owner so legacy deployments keep a
			// predictable administrator after upgrading.
			if err := tx.Where("id = ?", *workspace.OwnerUserID).First(&user).Error; err == nil {
				return tx.Model(&store.User{}).
					Where("id = ?", user.ID).
					Update("instance_role", store.InstanceRoleAdmin).Error
			}
		}
		if err := tx.Order("created_at ASC").First(&user).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return nil
			}
			return err
		}
		return tx.Model(&store.User{}).
			Where("id = ?", user.ID).
			Update("instance_role", store.InstanceRoleAdmin).Error
	})
}

// RunBackgroundSync refreshes external calendars on a fixed interval until the
// context is cancelled. The optional boot sync warms the cache after a restart.
func RunBackgroundSync(ctx context.Context, cfg config.Config, manager *external.Manager) {
	if cfg.ExternalSyncOnBoot {
		go manager.SyncAllWorkspaces(ctx)
	}
	ticker := time.NewTicker(cfg.ExternalSyncEvery)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			manager.SyncAllWorkspaces(ctx)
		}
	}
}

func (s *Server) ensureWorkspace() error {
	now := time.Now().UTC()
	return s.DB.Transaction(func(tx *gorm.DB) error {
		var workspace store.Workspace
		err := tx.Where("id = ?", s.Config.WorkspaceID).First(&workspace).Error
		if err == nil {
			return nil
		}
		if !errors.Is(err, gorm.ErrRecordNotFound) {
			return err
		}
		_, err = s.createWorkspaceTx(tx, s.Config.WorkspaceID, "", "清辉清单", now)
		return err
	})
}

// createWorkspaceTx seeds the structures every client assumes exist: the inbox
// project, starter categories and the fixed inbox board columns, so clients can
// rely on an existing inbox instead of special-casing a missing one.
func (s *Server) createWorkspaceTx(
	tx *gorm.DB,
	workspaceID, ownerUserID, name string,
	now time.Time,
) (store.Workspace, error) {
	workspaceID = strings.TrimSpace(workspaceID)
	if workspaceID == "" {
		workspaceID = newID("ws")
	}
	name = strings.TrimSpace(name)
	if name == "" {
		name = "清辉清单"
	}
	var owner *string
	if ownerUserID != "" {
		owner = &ownerUserID
	}
	workspace := store.Workspace{
		ID: workspaceID, OwnerUserID: owner, Name: name, Revision: 0, PurgeBoundary: new(int64),
		CreatedAt: now, UpdatedAt: now,
	}
	if err := tx.Create(&workspace).Error; err != nil {
		return store.Workspace{}, err
	}
	project := store.Project{
		ID: "inbox", WorkspaceID: workspace.ID, Name: "收集箱", Color: "#4772FA",
		SortOrder: -1_000_000, Version: 1, CreatedAt: now, UpdatedAt: now,
	}
	if err := tx.Create(&project).Error; err != nil {
		return store.Workspace{}, err
	}
	categories := []store.Category{
		{ID: "work", WorkspaceID: workspace.ID, Name: "工作", Color: "#E74C3C", Icon: "🎯", SortOrder: 10, Version: 1, CreatedAt: now, UpdatedAt: now},
		{ID: "study", WorkspaceID: workspace.ID, Name: "学习", Color: "#3498DB", Icon: "📖", SortOrder: 20, Version: 1, CreatedAt: now, UpdatedAt: now},
		{ID: "life", WorkspaceID: workspace.ID, Name: "生活", Color: "#27AE60", Icon: "☘️", SortOrder: 30, Version: 1, CreatedAt: now, UpdatedAt: now},
	}
	if err := tx.Create(&categories).Error; err != nil {
		return store.Workspace{}, err
	}
	columns := []store.KanbanColumn{
		{ID: "inbox__doing", WorkspaceID: workspace.ID, ProjectID: "inbox", Name: "进行中", Color: "#E74C3C", Icon: "⏳", IsFixed: true, SortOrder: 0, Version: 1, CreatedAt: now, UpdatedAt: now},
		{ID: "inbox__short_term", WorkspaceID: workspace.ID, ProjectID: "inbox", Name: "短期", Color: "#3498DB", Icon: "📋", SortOrder: 10, Version: 1, CreatedAt: now, UpdatedAt: now},
		{ID: "inbox__long_term", WorkspaceID: workspace.ID, ProjectID: "inbox", Name: "长期", Color: "#9B59B6", Icon: "🤔", SortOrder: 20, Version: 1, CreatedAt: now, UpdatedAt: now},
		{ID: "inbox__completed", WorkspaceID: workspace.ID, ProjectID: "inbox", Name: "已完成", Color: "#27AE60", Icon: "✅", IsFixed: true, SortOrder: 100, Version: 1, CreatedAt: now, UpdatedAt: now},
		{ID: "inbox__abandoned", WorkspaceID: workspace.ID, ProjectID: "inbox", Name: "放弃", Color: "#7F8C8D", Icon: "🚫", IsFixed: true, SortOrder: 110, Version: 1, CreatedAt: now, UpdatedAt: now},
	}
	if err := tx.Create(&columns).Error; err != nil {
		return store.Workspace{}, err
	}
	return workspace, nil
}

func requestWorkspace(r *http.Request) (store.Workspace, error) {
	principal := principalFromContext(r.Context())
	if principal == nil {
		return store.Workspace{}, errors.New("authentication required")
	}
	return principal.Workspace, nil
}

func advanceWorkspaceRevision(tx *gorm.DB, workspace *store.Workspace) error {
	// Other requests can commit after authentication supplied the workspace snapshot.
	if err := tx.Model(&store.Workspace{}).Where("id = ?", workspace.ID).UpdateColumns(map[string]any{
		"revision": gorm.Expr("revision + 1"), "updated_at": time.Now().UTC(),
	}).Error; err != nil {
		return err
	}
	return tx.Select("revision", "updated_at").Take(workspace, "id = ?", workspace.ID).Error
}

func appendSyncChange(tx *gorm.DB, workspace *store.Workspace, change *store.SyncChange) error {
	if err := advanceWorkspaceRevision(tx, workspace); err != nil {
		return err
	}
	change.WorkspaceID = workspace.ID
	change.Revision = workspace.Revision
	change.CreatedAt = workspace.UpdatedAt
	return tx.Create(change).Error
}

func (s *Server) me(w http.ResponseWriter, r *http.Request) {
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	principal := principalFromContext(r.Context())
	var identity store.SyncInstance
	if err := s.DB.First(&identity, "slot = 1").Error; err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"instanceId": identity.InstanceID, "purgeBoundary": workspace.PurgeBoundary,
		"capabilities":  []string{"sync-target-v1", "final-purge-v1"},
		"legacySession": principal.Session.CreatedAt.Before(identity.CreatedAt),
		"userId":        principal.User.ID, "email": principal.User.Email,
		"displayName": principal.User.DisplayName, "instanceRole": principal.User.InstanceRole,
		"workspaceId": workspace.ID, "workspaceName": workspace.Name,
		"revision": workspace.Revision,
		"scopes":   []string{"tasks:read", "tasks:write", "sync", "calendars:read"},
		"session": map[string]any{
			"id": principal.Session.ID, "expiresAt": principal.Session.ExpiresAt.UTC().Format(time.RFC3339),
		},
	})
}

func normalizedPriority(value string) (string, bool) {
	switch strings.ToLower(strings.TrimSpace(value)) {
	case "", "none":
		return "none", true
	case "low", "medium", "high":
		return strings.ToLower(strings.TrimSpace(value)), true
	default:
		return "", false
	}
}

// Lock before reading a version or receipt so the complete read/modify/write is serialized.
func lockWorkspace(tx *gorm.DB, id string) (store.Workspace, error) {
	var workspace store.Workspace
	if tx.Dialector.Name() == "sqlite" {
		// SQLite lacks SELECT FOR UPDATE. Obtain its writer lock before reading the receipt.
		if err := tx.Model(&store.Workspace{}).Where("id = ?", id).
			UpdateColumn("revision", gorm.Expr("revision")).Error; err != nil {
			return workspace, err
		}
	}
	if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Select("id", "revision").
		Take(&workspace, "id = ?", id).Error; err != nil {
		return workspace, err
	}

	return workspace, nil
}

func (s *Server) writeInWorkspace(workspace *store.Workspace, write func(*gorm.DB) error) error {
	// All writes take the workspace row lock first, so revision assignment and
	// mutation receipt checks are serialized across concurrent devices.
	return s.DB.Transaction(func(tx *gorm.DB) error {
		locked, err := lockWorkspace(tx, workspace.ID)
		if err != nil {
			return err
		}
		*workspace = locked
		return write(tx)
	})
}
