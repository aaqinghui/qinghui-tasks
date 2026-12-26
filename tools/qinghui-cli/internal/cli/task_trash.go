package cli

import (
	"context"
	"errors"
	"fmt"
	"net/url"
	"strings"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/api"
	"github.com/spf13/cobra"
)

func newTaskRestoreCommand(app *App) *cobra.Command {
	return &cobra.Command{
		Use:   "restore <任务 ID>",
		Short: "恢复最近删除的任务",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			client, err := app.Client("task.restore")
			if err != nil {
				return err
			}
			current, err := resolveTaskIncludingDeleted(cmd.Context(), client, args[0])
			if err != nil {
				return err
			}
			var response api.TaskResponse
			// The current version is a guard: if another device edited the
			// tombstone while it sat in the trash, the server returns CONFLICT.
			// Restoring an already restored task replays successfully.
			if err := client.Post(cmd.Context(), "/v1/tasks/"+url.PathEscape(current.ID)+"/restore",
				map[string]any{"version": current.Version}, "", &response); err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			fmt.Fprintf(app.Out, "已恢复：%s\n", response.Task.Title)
			return nil
		},
	}
}

func newTaskPurgeCommand(app *App) *cobra.Command {
	var yes bool
	command := &cobra.Command{
		Use:   "purge <任务 ID>",
		Short: "彻底删除最近删除的任务",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			if !yes {
				return NewUsageError("彻底删除需要显式传入 --yes")
			}
			client, err := app.Client("task.purge")
			if err != nil {
				return err
			}
			current, err := resolveTaskIncludingDeleted(cmd.Context(), client, args[0])
			if err != nil {
				return err
			}
			var response api.TaskResponse
			if err := client.Post(cmd.Context(), "/v1/tasks/"+url.PathEscape(current.ID)+"/purge",
				map[string]any{"version": current.Version}, "", &response); err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			fmt.Fprintf(app.Out, "已彻底删除：%s\n", response.Task.Title)
			return nil
		},
	}
	command.Flags().BoolVar(&yes, "yes", false, "确认彻底删除")
	return command
}

// resolveTaskIncludingDeleted resolves a task ID from the active list, the
// recently deleted list, or a single deleted task by full ID.
func resolveTaskIncludingDeleted(ctx context.Context, client *api.Client, value string) (api.Task, error) {
	id := strings.TrimSpace(value)
	if id == "" {
		return api.Task{}, NewUsageError("任务 ID 不能为空")
	}
	if strings.HasPrefix(id, "external::") {
		return api.Task{}, readOnlyExternalTaskError()
	}
	if len(id) >= 16 {
		var response api.TaskResponse
		err := client.Get(ctx, "/v1/tasks/"+url.PathEscape(id), url.Values{"includeDeleted": {"true"}}, &response)
		if err == nil {
			return response.Task, nil
		}
		var apiErr *api.APIError
		if !errors.As(err, &apiErr) || apiErr.Status != 404 {
			return api.Task{}, err
		}
	}
	var response api.TaskList
	if err := client.Get(ctx, "/v1/tasks", url.Values{"deleted": {"true"}, "limit": {"1000"}}, &response); err != nil {
		return api.Task{}, err
	}
	var matches []api.Task
	for _, task := range response.Tasks {
		if strings.HasPrefix(task.ID, id) {
			matches = append(matches, task)
		}
	}
	if len(matches) == 0 {
		return api.Task{}, NewError("NOT_FOUND", 4, fmt.Errorf("没有找到最近删除的任务：%s", id))
	}
	if len(matches) > 1 {
		return api.Task{}, NewError("AMBIGUOUS_TASK", 2, fmt.Errorf(
			"任务前缀不唯一：%s；候选：%s", id, taskIDs(matches, 5)))
	}
	return matches[0], nil
}
