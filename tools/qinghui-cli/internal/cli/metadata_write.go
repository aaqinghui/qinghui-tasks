// Project, category and tag writes send a mutation ID and a base version so the
// server can reject stale edits. Saved-filter writes use updatedAt/version with
// last-write-wins semantics and do not send a mutation ID. Create IDs are derived
// from idempotency keys, which keeps a retried create from making a second object;
// filter keys are scoped to server and session.

package cli

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/api"
	"github.com/spf13/cobra"
)

type categoryWriteData struct {
	Name    string `json:"name"`
	Color   string `json:"color"`
	Icon    string `json:"icon"`
	Deleted bool   `json:"deleted"`
}

type tagWriteData struct {
	ProjectID string `json:"projectId"`
	Name      string `json:"name"`
	Color     string `json:"color,omitempty"`
	Deleted   bool   `json:"deleted,omitempty"`
}

type filterSyncItem struct {
	ID         string          `json:"id"`
	MutationID string          `json:"mutationId,omitempty"`
	Name       string          `json:"name"`
	Criteria   json.RawMessage `json:"criteria"`
	UpdatedAt  int64           `json:"updatedAt"`
	Version    int64           `json:"version"`
	Deleted    bool            `json:"deleted"`
}

var metadataColorPattern = regexp.MustCompile("^(#[a-fA-F0-9]{6}|#[a-fA-F0-9]{8})$")

func newProjectCommand(app *App) *cobra.Command {
	command := &cobra.Command{
		Use:   "project",
		Short: "创建和修改清单",
	}
	command.AddCommand(newProjectCreateCommand(app), newProjectUpdateCommand(app))
	return command
}

func newProjectCreateCommand(app *App) *cobra.Command {
	var name, color, idempotencyKey string
	command := &cobra.Command{
		Use:   "create",
		Short: "创建清单",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			normalized, err := validateMetadataName(name)
			if err != nil {
				return err
			}
			id, mutationID := metadataCreateIdentity("proj", idempotencyKey)
			body := map[string]any{
				"id": id, "name": normalized,
				"mutationId": mutationID, "baseVersion": 0,
				"updatedAt": time.Now().UnixMilli(),
			}
			if strings.TrimSpace(color) != "" {
				if err := validateMetadataColor(color); err != nil {
					return err
				}
				body["color"] = strings.TrimSpace(color)
			}
			client, err := app.Client("project.create")
			if err != nil {
				return err
			}
			var response api.ProjectWriteResult
			if err := client.Post(cmd.Context(), "/v1/projects", body, "", &response); err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			fmt.Fprintf(app.Out, "已创建清单：%s（%s）\n", response.Project.Name, response.Project.ID)
			return nil
		},
	}
	command.Flags().StringVar(&name, "name", "", "清单名称")
	command.Flags().StringVar(&color, "color", "", "颜色 #RRGGBB 或 #RRGGBBAA")
	command.Flags().StringVar(&idempotencyKey, "idempotency-key", "", "幂等键；网络重试时复用")
	return command
}

func newProjectUpdateCommand(app *App) *cobra.Command {
	var name, color string
	var archive, unarchive bool
	command := &cobra.Command{
		Use:   "update <清单 ID>",
		Short: "修改清单名称、颜色或归档状态",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			if archive && unarchive {
				return NewUsageError("--archive 与 --unarchive 不能同时使用")
			}
			if !cmd.Flags().Changed("name") && !cmd.Flags().Changed("color") && !archive && !unarchive {
				return NewUsageError("没有提供需要修改的字段")
			}
			raw, err := fetchMetadata(app, cmd.Context(), "project.update")
			if err != nil {
				return err
			}
			// The API expects the full editable snapshot, so start from the
			// server's current values and apply only the flags that changed.
			current, err := resolveMetadataItem(items(raw["projects"]), args[0], "清单")
			if err != nil {
				return err
			}
			nextName := metadataString(current, "name")
			if cmd.Flags().Changed("name") {
				nextName, err = validateMetadataName(name)
				if err != nil {
					return err
				}
			}
			nextColor := metadataString(current, "color")
			if nextColor == "" {
				nextColor = "#4772FA"
			}
			if cmd.Flags().Changed("color") {
				if err := validateMetadataColor(color); err != nil {
					return err
				}
				nextColor = strings.TrimSpace(color)
			}
			nextArchived, _ := current["archived"].(bool)
			if archive {
				nextArchived = true
			} else if unarchive {
				nextArchived = false
			}
			id := metadataString(current, "id")
			body := map[string]any{
				"name": nextName, "color": nextColor, "archived": nextArchived,
				"mutationId": newMutationID("project"), "baseVersion": metadataInt64(current, "version"),
				"updatedAt": time.Now().UnixMilli(),
			}
			client, err := app.Client("project.update")
			if err != nil {
				return err
			}
			var response api.ProjectWriteResult
			if err := client.Patch(cmd.Context(), "/v1/projects/"+url.PathEscape(id), body, &response); err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			fmt.Fprintf(app.Out, "已更新清单：%s（%s）\n", response.Project.Name, response.Project.ID)
			return nil
		},
	}
	command.Flags().StringVar(&name, "name", "", "新名称")
	command.Flags().StringVar(&color, "color", "", "新颜色 #RRGGBB 或 #RRGGBBAA")
	command.Flags().BoolVar(&archive, "archive", false, "归档清单")
	command.Flags().BoolVar(&unarchive, "unarchive", false, "取消归档")
	return command
}

func newCategoryCommand(app *App) *cobra.Command {
	command := &cobra.Command{
		Use:   "category",
		Short: "创建、修改和删除分类",
	}
	command.AddCommand(
		newCategoryCreateCommand(app),
		newCategoryUpdateCommand(app),
		newCategoryDeleteCommand(app),
	)
	return command
}

func newCategoryCreateCommand(app *App) *cobra.Command {
	var name, color, icon, idempotencyKey string
	command := &cobra.Command{
		Use:   "create",
		Short: "创建分类",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			normalized, err := validateMetadataName(name)
			if err != nil {
				return err
			}
			nextColor := "#4772FA"
			if strings.TrimSpace(color) != "" {
				if err := validateMetadataColor(color); err != nil {
					return err
				}
				nextColor = strings.TrimSpace(color)
			}
			if err := validateMetadataIcon(icon); err != nil {
				return err
			}
			client, err := app.Client("category.create")
			if err != nil {
				return err
			}
			id, mutationID := metadataCreateIdentity("cat", idempotencyKey)
			response, err := putOrganizer(cmd.Context(), client, "category", id, mutationID, 0, categoryWriteData{
				Name: normalized, Color: nextColor, Icon: icon,
			})
			if err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			fmt.Fprintf(app.Out, "已创建分类：%s（%s）\n", normalized, id)
			return nil
		},
	}
	command.Flags().StringVar(&name, "name", "", "分类名称")
	command.Flags().StringVar(&color, "color", "", "颜色 #RRGGBB 或 #RRGGBBAA")
	command.Flags().StringVar(&icon, "icon", "", "图标，最多 16 个字符")
	command.Flags().StringVar(&idempotencyKey, "idempotency-key", "", "幂等键；网络重试时复用")
	return command
}

func newCategoryUpdateCommand(app *App) *cobra.Command {
	var name, color, icon string
	command := &cobra.Command{
		Use:   "update <分类 ID>",
		Short: "修改分类名称、颜色或图标",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			if !cmd.Flags().Changed("name") && !cmd.Flags().Changed("color") && !cmd.Flags().Changed("icon") {
				return NewUsageError("没有提供需要修改的字段")
			}
			raw, err := fetchMetadata(app, cmd.Context(), "category.update")
			if err != nil {
				return err
			}
			current, err := resolveMetadataItem(items(raw["categories"]), args[0], "分类")
			if err != nil {
				return err
			}
			nextName := metadataString(current, "name")
			if cmd.Flags().Changed("name") {
				nextName, err = validateMetadataName(name)
				if err != nil {
					return err
				}
			}
			nextColor := metadataString(current, "color")
			if nextColor == "" {
				nextColor = "#4772FA"
			}
			if cmd.Flags().Changed("color") {
				if err := validateMetadataColor(color); err != nil {
					return err
				}
				nextColor = strings.TrimSpace(color)
			}
			nextIcon := metadataString(current, "icon")
			if cmd.Flags().Changed("icon") {
				if err := validateMetadataIcon(icon); err != nil {
					return err
				}
				nextIcon = icon
			}
			client, err := app.Client("category.update")
			if err != nil {
				return err
			}
			id := metadataString(current, "id")
			response, err := putOrganizer(cmd.Context(), client, "category", id, newMutationID("category"), metadataInt64(current, "version"), categoryWriteData{
				Name: nextName, Color: nextColor, Icon: nextIcon,
			})
			if err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			fmt.Fprintf(app.Out, "已更新分类：%s（%s）\n", nextName, id)
			return nil
		},
	}
	command.Flags().StringVar(&name, "name", "", "新名称")
	command.Flags().StringVar(&color, "color", "", "新颜色 #RRGGBB 或 #RRGGBBAA")
	command.Flags().StringVar(&icon, "icon", "", "新图标，最多 16 个字符")
	return command
}

func newCategoryDeleteCommand(app *App) *cobra.Command {
	var yes bool
	command := &cobra.Command{
		Use:   "delete <分类 ID>",
		Short: "删除分类",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			if !yes {
				return NewUsageError("删除分类需要显式传入 --yes")
			}
			raw, err := fetchMetadata(app, cmd.Context(), "category.delete")
			if err != nil {
				return err
			}
			current, err := resolveMetadataItem(items(raw["categories"]), args[0], "分类")
			if err != nil {
				return err
			}
			client, err := app.Client("category.delete")
			if err != nil {
				return err
			}
			id := metadataString(current, "id")
			color := metadataString(current, "color")
			if color == "" {
				color = "#4772FA"
			}
			response, err := putOrganizer(cmd.Context(), client, "category", id, newMutationID("category"), metadataInt64(current, "version"), categoryWriteData{
				Name: metadataString(current, "name"), Color: color,
				Icon: metadataString(current, "icon"), Deleted: true,
			})
			if err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			fmt.Fprintf(app.Out, "已删除分类：%s（%s）\n", metadataString(current, "name"), id)
			return nil
		},
	}
	command.Flags().BoolVar(&yes, "yes", false, "确认删除")
	return command
}

func newTagCommand(app *App) *cobra.Command {
	command := &cobra.Command{
		Use:   "tag",
		Short: "创建、修改和删除清单标签",
	}
	command.AddCommand(
		newTagCreateCommand(app),
		newTagUpdateCommand(app),
		newTagDeleteCommand(app),
	)
	return command
}

func newTagCreateCommand(app *App) *cobra.Command {
	var project, name, color, idempotencyKey string
	command := &cobra.Command{
		Use:   "create",
		Short: "创建清单标签",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			if strings.TrimSpace(project) == "" {
				return NewUsageError("--project 不能为空")
			}
			normalized, err := validateMetadataName(name)
			if err != nil {
				return err
			}
			nextColor := "#4772FA"
			if strings.TrimSpace(color) != "" {
				if err := validateMetadataColor(color); err != nil {
					return err
				}
				nextColor = strings.TrimSpace(color)
			}
			client, err := app.Client("tag.create")
			if err != nil {
				return err
			}
			id, mutationID := metadataCreateIdentity("tag", idempotencyKey)
			response, err := putOrganizer(cmd.Context(), client, "tag", id, mutationID, 0, tagWriteData{
				ProjectID: strings.TrimSpace(project), Name: normalized, Color: nextColor,
			})
			if err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			fmt.Fprintf(app.Out, "已创建标签：%s（%s）\n", normalized, id)
			return nil
		},
	}
	command.Flags().StringVar(&project, "project", "", "所属清单 ID")
	command.Flags().StringVar(&name, "name", "", "标签名称")
	command.Flags().StringVar(&color, "color", "", "颜色 #RRGGBB 或 #RRGGBBAA")
	command.Flags().StringVar(&idempotencyKey, "idempotency-key", "", "幂等键；网络重试时复用")
	return command
}

func newTagUpdateCommand(app *App) *cobra.Command {
	var name, color string
	command := &cobra.Command{
		Use:   "update <标签 ID>",
		Short: "修改标签名称或颜色",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			if !cmd.Flags().Changed("name") && !cmd.Flags().Changed("color") {
				return NewUsageError("没有提供需要修改的字段")
			}
			current, err := resolveMetadataTag(app, cmd.Context(), "tag.update", args[0])
			if err != nil {
				return err
			}
			nextName := metadataString(current, "name")
			if cmd.Flags().Changed("name") {
				nextName, err = validateMetadataName(name)
				if err != nil {
					return err
				}
			}
			nextColor := metadataString(current, "color")
			if nextColor == "" {
				nextColor = "#4772FA"
			}
			if cmd.Flags().Changed("color") {
				if err := validateMetadataColor(color); err != nil {
					return err
				}
				nextColor = strings.TrimSpace(color)
			}
			client, err := app.Client("tag.update")
			if err != nil {
				return err
			}
			id := metadataString(current, "id")
			response, err := putOrganizer(cmd.Context(), client, "tag", id, newMutationID("tag"), metadataInt64(current, "version"), tagWriteData{
				ProjectID: metadataString(current, "projectId"), Name: nextName, Color: nextColor,
			})
			if err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			fmt.Fprintf(app.Out, "已更新标签：%s（%s）\n", nextName, id)
			return nil
		},
	}
	command.Flags().StringVar(&name, "name", "", "新名称")
	command.Flags().StringVar(&color, "color", "", "新颜色 #RRGGBB 或 #RRGGBBAA")
	return command
}

func newTagDeleteCommand(app *App) *cobra.Command {
	var yes bool
	command := &cobra.Command{
		Use:   "delete <标签 ID>",
		Short: "删除标签",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			if !yes {
				return NewUsageError("删除标签需要显式传入 --yes")
			}
			current, err := resolveMetadataTag(app, cmd.Context(), "tag.delete", args[0])
			if err != nil {
				return err
			}
			client, err := app.Client("tag.delete")
			if err != nil {
				return err
			}
			id := metadataString(current, "id")
			response, err := putOrganizer(cmd.Context(), client, "tag", id, newMutationID("tag"), metadataInt64(current, "version"), tagWriteData{
				ProjectID: metadataString(current, "projectId"), Name: metadataString(current, "name"),
				Color: metadataString(current, "color"), Deleted: true,
			})
			if err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			fmt.Fprintf(app.Out, "已删除标签：%s（%s）\n", metadataString(current, "name"), id)
			return nil
		},
	}
	command.Flags().BoolVar(&yes, "yes", false, "确认删除")
	return command
}

func newFilterCommand(app *App) *cobra.Command {
	command := &cobra.Command{
		Use:   "filter",
		Short: "创建、修改和删除命名筛选器",
	}
	command.AddCommand(
		newFilterCreateCommand(app),
		newFilterUpdateCommand(app),
		newFilterDeleteCommand(app),
	)
	return command
}

func newFilterCreateCommand(app *App) *cobra.Command {
	var name, criteria, idempotencyKey string
	command := &cobra.Command{
		Use:   "create",
		Short: "创建命名筛选器",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			normalized, err := validateMetadataName(name)
			if err != nil {
				return err
			}
			rawCriteria, err := validateCriteriaJSON(criteria)
			if err != nil {
				return err
			}
			client, err := app.Client("filter.create")
			if err != nil {
				return err
			}
			id, mutationID := metadataCreateIdentity("filter", filterIdentityKey(app, idempotencyKey))
			response, err := postFilterSync(cmd.Context(), client, filterSyncItem{
				ID: id, MutationID: mutationID, Name: normalized, Criteria: rawCriteria,
				UpdatedAt: time.Now().UnixMilli(), Version: 1,
			})
			if err != nil {
				return err
			}
			if err := verifyFilterWrite(response, id, normalized, rawCriteria, false); err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			fmt.Fprintf(app.Out, "已创建筛选器：%s（%s）\n", normalized, id)
			return nil
		},
	}
	command.Flags().StringVar(&name, "name", "", "筛选器名称")
	command.Flags().StringVar(&criteria, "criteria-json", "", "筛选条件 JSON 对象")
	command.Flags().StringVar(&idempotencyKey, "idempotency-key", "", "幂等键；网络重试时复用")
	return command
}

func newFilterUpdateCommand(app *App) *cobra.Command {
	var name, criteria string
	command := &cobra.Command{
		Use:   "update <筛选器 ID>",
		Short: "修改筛选器名称或条件",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			if !cmd.Flags().Changed("name") && !cmd.Flags().Changed("criteria-json") {
				return NewUsageError("没有提供需要修改的字段")
			}
			raw, err := fetchMetadata(app, cmd.Context(), "filter.update")
			if err != nil {
				return err
			}
			current, err := resolveMetadataItem(items(raw["filters"]), args[0], "筛选器")
			if err != nil {
				return err
			}
			nextName := metadataString(current, "name")
			if cmd.Flags().Changed("name") {
				nextName, err = validateMetadataName(name)
				if err != nil {
					return err
				}
			}
			rawCriteria, err := metadataCriteria(current)
			if err != nil {
				return err
			}
			if cmd.Flags().Changed("criteria-json") {
				rawCriteria, err = validateCriteriaJSON(criteria)
				if err != nil {
					return err
				}
			}
			client, err := app.Client("filter.update")
			if err != nil {
				return err
			}
			id := metadataString(current, "id")
			response, err := postFilterSync(cmd.Context(), client, filterSyncItem{
				ID: id, Name: nextName, Criteria: rawCriteria,
				UpdatedAt: metadataWriteTimestamp(current), Version: metadataInt64(current, "version"),
			})
			if err != nil {
				return err
			}
			if err := verifyFilterWrite(response, id, nextName, rawCriteria, false); err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			fmt.Fprintf(app.Out, "已更新筛选器：%s（%s）\n", nextName, id)
			return nil
		},
	}
	command.Flags().StringVar(&name, "name", "", "新名称")
	command.Flags().StringVar(&criteria, "criteria-json", "", "新筛选条件 JSON 对象")
	return command
}

func newFilterDeleteCommand(app *App) *cobra.Command {
	var yes bool
	command := &cobra.Command{
		Use:   "delete <筛选器 ID>",
		Short: "删除命名筛选器",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			if !yes {
				return NewUsageError("删除筛选器需要显式传入 --yes")
			}
			raw, err := fetchMetadata(app, cmd.Context(), "filter.delete")
			if err != nil {
				return err
			}
			current, err := resolveMetadataItem(items(raw["filters"]), args[0], "筛选器")
			if err != nil {
				return err
			}
			rawCriteria, err := metadataCriteria(current)
			if err != nil {
				return err
			}
			client, err := app.Client("filter.delete")
			if err != nil {
				return err
			}
			id := metadataString(current, "id")
			response, err := postFilterSync(cmd.Context(), client, filterSyncItem{
				ID: id, Name: metadataString(current, "name"), Criteria: rawCriteria,
				UpdatedAt: metadataWriteTimestamp(current), Version: metadataInt64(current, "version"), Deleted: true,
			})
			if err != nil {
				return err
			}
			if err := verifyFilterWrite(response, id, metadataString(current, "name"), rawCriteria, true); err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			fmt.Fprintf(app.Out, "已删除筛选器：%s（%s）\n", metadataString(current, "name"), id)
			return nil
		},
	}
	command.Flags().BoolVar(&yes, "yes", false, "确认删除")
	return command
}

func putOrganizer(
	ctx context.Context, client *api.Client, kind, id, mutationID string, baseVersion int64, data any,
) (api.OrganizerResult, error) {
	// baseVersion is the version the caller read; the server returns CONFLICT
	// instead of overwriting a newer edit from another device.
	encoded, err := json.Marshal(data)
	if err != nil {
		return api.OrganizerResult{}, NewError("INTERNAL", 1, err)
	}
	body := map[string]any{
		"mutationId": mutationID, "baseVersion": baseVersion,
		"updatedAt": time.Now().UnixMilli(), "data": json.RawMessage(encoded),
	}
	var result api.OrganizerResult
	err = client.Put(ctx, "/v1/organizer/"+kind+"/"+url.PathEscape(id), body, &result)
	return result, err
}

func postFilterSync(ctx context.Context, client *api.Client, item filterSyncItem) (api.FilterSyncResult, error) {
	var result api.FilterSyncResult
	body := map[string]any{"filters": []filterSyncItem{item}}
	err := client.Post(ctx, "/v1/filters/sync", body, "", &result)
	return result, err
}

// metadataWriteTimestamp keeps a local write newer than the server row it was based on,
// so a clock-skewed remote edit cannot make the server silently skip this update.
func metadataWriteTimestamp(item map[string]any) int64 {
	now := time.Now().UnixMilli()
	if remote := metadataInt64(item, "updatedAt"); remote >= now {
		return remote + 1
	}
	return now
}

func verifyFilterWrite(result api.FilterSyncResult, id, name string, criteria json.RawMessage, deleted bool) error {
	// Filter sync is last-write-wins and may ignore an update whose timestamp is
	// older; checking the echoed row catches that instead of reporting success.
	for _, filter := range result.Filters {
		if filter.ID != id {
			continue
		}
		if filter.Deleted != deleted || (!deleted && filter.Name != name) ||
			(!deleted && !sameJSON(filter.Criteria, criteria)) {
			return NewError("CONFLICT", 5, fmt.Errorf("筛选器写入未生效，请重新查询后再试"))
		}
		return nil
	}
	return NewError("CONFLICT", 5, fmt.Errorf("筛选器写入未生效，请重新查询后再试"))
}

func sameJSON(left, right json.RawMessage) bool {
	var leftBuffer, rightBuffer bytes.Buffer
	if json.Compact(&leftBuffer, left) != nil || json.Compact(&rightBuffer, right) != nil {
		return false
	}
	return leftBuffer.String() == rightBuffer.String()
}

// filterIdentityKey scopes a user-supplied idempotency key to the current server and
// session, keeping derived filter ids from colliding across workspaces.
func filterIdentityKey(app *App, idempotencyKey string) string {
	if strings.TrimSpace(idempotencyKey) == "" {
		return ""
	}
	base, _ := app.BaseURL(false)
	return base + "\x00" + app.Token() + "\x00" + idempotencyKey
}

func resolveMetadataTag(app *App, ctx context.Context, command, value string) (map[string]any, error) {
	raw, err := fetchMetadata(app, ctx, command)
	if err != nil {
		return nil, err
	}
	var tags []map[string]any
	for _, project := range items(raw["projects"]) {
		projectID := metadataString(project, "id")
		for _, tag := range items(project["tags"]) {
			tag["projectId"] = projectID
			tags = append(tags, tag)
		}
	}
	return resolveMetadataItem(tags, value, "标签")
}

func resolveMetadataItem(rows []map[string]any, value, label string) (map[string]any, error) {
	id := strings.TrimSpace(value)
	if id == "" {
		return nil, NewUsageError(label + " ID 不能为空")
	}
	for _, row := range rows {
		if metadataString(row, "id") == id {
			return row, nil
		}
	}
	var matches []map[string]any
	for _, row := range rows {
		if strings.HasPrefix(metadataString(row, "id"), id) {
			matches = append(matches, row)
		}
	}
	if len(matches) == 0 {
		return nil, NewError("NOT_FOUND", 4, fmt.Errorf("没有找到%s：%s", label, id))
	}
	if len(matches) > 1 {
		return nil, NewUsageError(fmt.Sprintf("%s ID 前缀不唯一：%s", label, id))
	}
	return matches[0], nil
}

func validateMetadataName(value string) (string, error) {
	trimmed := strings.TrimSpace(value)
	if trimmed == "" {
		return "", NewUsageError("名称不能为空")
	}
	if utf8.RuneCountInString(trimmed) > 120 {
		return "", NewUsageError("名称不能超过 120 字")
	}
	return trimmed, nil
}

func validateMetadataColor(value string) error {
	if !metadataColorPattern.MatchString(strings.TrimSpace(value)) {
		return NewUsageError("颜色必须是 #RRGGBB 或 #RRGGBBAA")
	}
	return nil
}

func validateMetadataIcon(value string) error {
	if utf8.RuneCountInString(value) > 16 {
		return NewUsageError("图标不能超过 16 个字符")
	}
	return nil
}

func validateCriteriaJSON(value string) (json.RawMessage, error) {
	raw := strings.TrimSpace(value)
	if raw == "" {
		return nil, NewUsageError("--criteria-json 不能为空")
	}
	var object map[string]any
	if err := json.Unmarshal([]byte(raw), &object); err != nil || object == nil {
		return nil, NewUsageError("--criteria-json 必须是 JSON 对象")
	}
	return json.RawMessage(raw), nil
}

func metadataCriteria(item map[string]any) (json.RawMessage, error) {
	value, ok := item["criteria"]
	if !ok || value == nil {
		return json.RawMessage(`{}`), nil
	}
	encoded, err := json.Marshal(value)
	if err != nil {
		return nil, NewError("INTERNAL", 1, err)
	}
	return json.RawMessage(encoded), nil
}

func metadataString(item map[string]any, key string) string {
	value, ok := item[key]
	if !ok || value == nil {
		return ""
	}
	return fmt.Sprint(value)
}

func metadataInt64(item map[string]any, key string) int64 {
	// Metadata is decoded into map[string]any, so numbers may arrive as float64,
	// json.Number or string depending on the decoder path.
	switch value := item[key].(type) {
	case float64:
		return int64(value)
	case int64:
		return value
	case int:
		return int64(value)
	case json.Number:
		parsed, _ := value.Int64()
		return parsed
	case string:
		parsed, _ := strconv.ParseInt(value, 10, 64)
		return parsed
	default:
		return 0
	}
}

// metadataCreateIdentity derives the object id and mutation id from a caller-supplied key.
// Reusing the key on a retry sends the same mutation, so the server replays the receipt
// instead of creating a second project, category, tag or filter.
func metadataCreateIdentity(prefix, idempotencyKey string) (string, string) {
	key := strings.TrimSpace(idempotencyKey)
	if key == "" {
		return newClientID(prefix), newMutationID(prefix)
	}
	digest := sha256.Sum256([]byte(key))
	return prefix + "_" + hex.EncodeToString(digest[:8]), prefix + "_idem_" + hex.EncodeToString(digest[:12])
}

func newMutationID(prefix string) string {
	raw := make([]byte, 12)
	if _, err := rand.Read(raw); err != nil {
		return fmt.Sprintf("%s_%d", prefix, time.Now().UnixNano())
	}
	return prefix + "_" + hex.EncodeToString(raw)
}

func newClientID(prefix string) string {
	raw := make([]byte, 8)
	if _, err := rand.Read(raw); err != nil {
		return fmt.Sprintf("%s_%d", prefix, time.Now().UnixNano())
	}
	return prefix + "_" + hex.EncodeToString(raw)
}
