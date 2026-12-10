package cli

import (
	"fmt"
	"net/url"
	"strings"
	"time"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/api"
	"github.com/spf13/cobra"
)

type batchUpdate struct {
	TaskID  string   `json:"taskId"`
	Version int64    `json:"version"`
	Task    api.Task `json:"task"`
}

type batchFailure struct {
	TaskID  string `json:"taskId"`
	Code    string `json:"code"`
	Message string `json:"message"`
	Exit    int    `json:"-"`
}

// batchResult is the agent-visible outcome of a batch command: successful
// updates and per-task failures are reported together because batches are
// intentionally not atomic.
type batchResult struct {
	Updated []batchUpdate  `json:"updated"`
	Failed  []batchFailure `json:"failed"`
}

func newTaskBatchRescheduleCommand(app *App) *cobra.Command {
	var ids []string
	var date, clock, endDate, endTime, taskTimezone string
	command := &cobra.Command{
		Use:   "batch-reschedule",
		Short: "批量修改任务日期和时间",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			ids = uniqueStrings(ids)
			if len(ids) == 0 {
				return NewUsageError("至少需要一个 --id")
			}
			if strings.TrimSpace(date) == "" {
				return NewUsageError("--date 不能为空")
			}
			if err := validateDateFlag("--date", date); err != nil {
				return err
			}
			if clock != "" {
				if err := validateTimeFlag("--time", clock); err != nil {
					return err
				}
			}
			if endDate != "" {
				if err := validateDateFlag("--end-date", endDate); err != nil {
					return err
				}
				if endDate < date {
					return NewUsageError("--end-date 不能早于 --date")
				}
			}
			if endTime != "" {
				if err := validateTimeFlag("--end-time", endTime); err != nil {
					return err
				}
			}
			if taskTimezone != "" {
				if err := validateTaskTimezone(taskTimezone); err != nil {
					return err
				}
			}
			client, err := app.Client("task.batch-reschedule")
			if err != nil {
				return err
			}
			// Each task is resolved and patched independently: one failure must
			// not roll back or skip the remaining tasks.
			result := batchResult{
				Updated: make([]batchUpdate, 0, len(ids)),
				Failed:  make([]batchFailure, 0),
			}
			for _, id := range ids {
				current, resolveErr := resolveTask(cmd.Context(), client, id)
				if resolveErr != nil {
					result.Failed = append(result.Failed, batchFailureFromError(id, resolveErr))
					continue
				}
				patch := map[string]any{"version": current.Version, "dueDate": date}
				if clock != "" {
					patch["dueTime"] = clock
				}
				if endDate != "" {
					patch["endDate"] = endDate
				}
				if endTime != "" {
					patch["endTime"] = endTime
				}
				if taskTimezone != "" {
					patch["timezone"] = taskTimezone
				}
				var response api.TaskResponse
				if patchErr := client.Patch(cmd.Context(), "/v1/tasks/"+url.PathEscape(current.ID), patch, &response); patchErr != nil {
					result.Failed = append(result.Failed, batchFailureFromError(id, patchErr))
					continue
				}
				result.Updated = append(result.Updated, batchUpdate{
					TaskID: response.Task.ID, Version: response.Task.Version, Task: response.Task,
				})
			}
			return printBatchResult(app, result)
		},
	}
	command.Flags().StringArrayVar(&ids, "id", nil, "任务 ID，可重复")
	command.Flags().StringVar(&date, "date", "", "新日期 YYYY-MM-DD")
	command.Flags().StringVar(&clock, "time", "", "新开始时间 HH:mm")
	command.Flags().StringVar(&endDate, "end-date", "", "新结束日期 YYYY-MM-DD")
	command.Flags().StringVar(&endTime, "end-time", "", "新结束时间 HH:mm")
	command.Flags().StringVar(&taskTimezone, "task-timezone", "", "任务级 IANA 时区")
	return command
}

func newTaskBatchMoveCommand(app *App) *cobra.Command {
	var ids []string
	var project string
	command := &cobra.Command{
		Use:   "batch-move",
		Short: "批量移动任务到清单",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			ids = uniqueStrings(ids)
			if len(ids) == 0 {
				return NewUsageError("至少需要一个 --id")
			}
			if strings.TrimSpace(project) == "" {
				return NewUsageError("--project 不能为空")
			}
			client, err := app.Client("task.batch-move")
			if err != nil {
				return err
			}
			result := batchResult{
				Updated: make([]batchUpdate, 0, len(ids)),
				Failed:  make([]batchFailure, 0),
			}
			for _, id := range ids {
				current, resolveErr := resolveTask(cmd.Context(), client, id)
				if resolveErr != nil {
					result.Failed = append(result.Failed, batchFailureFromError(id, resolveErr))
					continue
				}
				var response api.TaskResponse
				moveErr := client.Post(cmd.Context(), "/v1/tasks/"+url.PathEscape(current.ID)+"/move",
					map[string]any{"projectId": project, "version": current.Version}, "", &response)
				if moveErr != nil {
					result.Failed = append(result.Failed, batchFailureFromError(id, moveErr))
					continue
				}
				result.Updated = append(result.Updated, batchUpdate{
					TaskID: response.Task.ID, Version: response.Task.Version, Task: response.Task,
				})
			}
			return printBatchResult(app, result)
		},
	}
	command.Flags().StringArrayVar(&ids, "id", nil, "任务 ID，可重复")
	command.Flags().StringVar(&project, "project", "", "目标清单 ID")
	return command
}

func batchFailureFromError(taskID string, err error) batchFailure {
	mapped := MapError(err)
	if mapped == nil {
		return batchFailure{TaskID: taskID, Code: "INTERNAL", Message: "未知错误", Exit: 1}
	}
	return batchFailure{
		TaskID: taskID, Code: mapped.Code, Message: localizedMessage(mapped), Exit: mapped.ExitCode,
	}
}

func printBatchResult(app *App, result batchResult) error {
	if app.JSONOutput() {
		app.PrintJSON(result)
	} else {
		for _, item := range result.Updated {
			fmt.Fprintf(app.Out, "已更新：%s %s\n", shortID(item.TaskID), item.Task.Title)
		}
		for _, item := range result.Failed {
			fmt.Fprintf(app.Out, "失败：%s %s\n", shortID(item.TaskID), item.Message)
		}
		fmt.Fprintf(app.Out, "已更新 %d 个，失败 %d 个\n", len(result.Updated), len(result.Failed))
	}
	if len(result.Failed) == 0 {
		return nil
	}
	// Partial success still exits non-zero so scripts cannot mistake a batch with
	// failures for a clean run; the JSON body carries which tasks were updated.
	return batchFailureError(result.Failed)
}

func batchFailureError(failures []batchFailure) error {
	code := failures[0].Code
	exit := failures[0].Exit
	if exit == 0 {
		exit = 1
	}
	for _, failure := range failures {
		// A conflict anywhere is the most actionable outcome: the caller must
		// refresh before retrying, even if another task failed for another reason.
		if failure.Code == "CONFLICT" {
			return NewError("CONFLICT", 5, fmt.Errorf("%d 个任务更新失败", len(failures)))
		}
	}
	return NewError(code, exit, fmt.Errorf("%d 个任务更新失败", len(failures)))
}

func uniqueStrings(values []string) []string {
	// Duplicate --id values would otherwise be applied twice and the second
	// write would conflict with the first.
	seen := map[string]bool{}
	result := make([]string, 0, len(values))
	for _, value := range values {
		value = strings.TrimSpace(value)
		if value == "" || seen[value] {
			continue
		}
		seen[value] = true
		result = append(result, value)
	}
	return result
}

func validateDateFlag(name, value string) error {
	if _, err := time.Parse("2006-01-02", strings.TrimSpace(value)); err != nil {
		return NewUsageError(name + " 必须是 YYYY-MM-DD")
	}
	return nil
}

func validateTimeFlag(name, value string) error {
	if _, err := time.Parse("15:04", strings.TrimSpace(value)); err != nil {
		return NewUsageError(name + " 必须是 HH:mm")
	}
	return nil
}
