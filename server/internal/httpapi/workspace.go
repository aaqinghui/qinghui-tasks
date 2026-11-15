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
)

func EnsureWorkspace(db *gorm.DB, cfg config.Config, manager *external.Manager) error {
	server := &Server{DB: db, Config: cfg, External: manager}
	return server.ensureWorkspace()
}

func RunBackgroundSync(ctx context.Context, cfg config.Config, manager *external.Manager) {
	if cfg.ExternalSyncOnBoot {
		go manager.SyncAll(ctx, cfg.WorkspaceID)
	}
	ticker := time.NewTicker(cfg.ExternalSyncEvery)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			manager.SyncAll(ctx, cfg.WorkspaceID)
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
		workspace = store.Workspace{
			ID: s.Config.WorkspaceID, Name: "清辉清单", Revision: 0,
			CreatedAt: now, UpdatedAt: now,
		}
		if err := tx.Create(&workspace).Error; err != nil {
			return err
		}
		project := store.Project{
			ID: "inbox", WorkspaceID: workspace.ID, Name: "收集箱", Color: "#4772FA",
			SortOrder: -1_000_000, Version: 1, CreatedAt: now, UpdatedAt: now,
		}
		if err := tx.Create(&project).Error; err != nil {
			return err
		}
		categories := []store.Category{
			{ID: "work", WorkspaceID: workspace.ID, Name: "工作", Color: "#E74C3C", Icon: "🎯", SortOrder: 10, Version: 1, CreatedAt: now, UpdatedAt: now},
			{ID: "study", WorkspaceID: workspace.ID, Name: "学习", Color: "#3498DB", Icon: "📖", SortOrder: 20, Version: 1, CreatedAt: now, UpdatedAt: now},
			{ID: "life", WorkspaceID: workspace.ID, Name: "生活", Color: "#27AE60", Icon: "☘️", SortOrder: 30, Version: 1, CreatedAt: now, UpdatedAt: now},
		}
		if err := tx.Create(&categories).Error; err != nil {
			return err
		}
		columns := []store.KanbanColumn{
			{ID: "inbox__doing", WorkspaceID: workspace.ID, ProjectID: "inbox", Name: "进行中", Color: "#E74C3C", Icon: "⏳", IsFixed: true, SortOrder: 0, Version: 1, CreatedAt: now, UpdatedAt: now},
			{ID: "inbox__short_term", WorkspaceID: workspace.ID, ProjectID: "inbox", Name: "短期", Color: "#3498DB", Icon: "📋", SortOrder: 10, Version: 1, CreatedAt: now, UpdatedAt: now},
			{ID: "inbox__long_term", WorkspaceID: workspace.ID, ProjectID: "inbox", Name: "长期", Color: "#9B59B6", Icon: "🤔", SortOrder: 20, Version: 1, CreatedAt: now, UpdatedAt: now},
			{ID: "inbox__completed", WorkspaceID: workspace.ID, ProjectID: "inbox", Name: "已完成", Color: "#27AE60", Icon: "✅", IsFixed: true, SortOrder: 100, Version: 1, CreatedAt: now, UpdatedAt: now},
			{ID: "inbox__abandoned", WorkspaceID: workspace.ID, ProjectID: "inbox", Name: "放弃", Color: "#7F8C8D", Icon: "🚫", IsFixed: true, SortOrder: 110, Version: 1, CreatedAt: now, UpdatedAt: now},
		}
		return tx.Create(&columns).Error
	})
}

func (s *Server) workspace(tx *gorm.DB) (store.Workspace, error) {
	var workspace store.Workspace
	if err := tx.Where("id = ?", s.Config.WorkspaceID).First(&workspace).Error; err != nil {
		return workspace, err
	}
	return workspace, nil
}

func (s *Server) me(w http.ResponseWriter, r *http.Request) {
	workspace, err := s.workspace(s.DB)
	if err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"userId": "owner", "workspaceId": workspace.ID, "workspaceName": workspace.Name,
		"revision": workspace.Revision, "scopes": []string{"tasks:read", "tasks:write", "sync", "calendars:read"},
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
