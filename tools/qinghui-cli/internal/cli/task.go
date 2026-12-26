// Task commands for people and agents: add (natural language or structured),
// list, show, edit, complete, move, delete, restore and purge. JSON output and
// exit codes are part of the agent contract, so response structs and stable
// error codes must not change casually. Task IDs may be shortened to an
// unambiguous prefix; read-only external events are rejected before any write.

package cli

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/url"
	"strconv"
	"strings"
	"text/tabwriter"
	"time"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/api"
	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/lunar"
	"github.com/spf13/cobra"
)

type taskFlags struct {
	title          string
	note           string
	deadline       string
	date           string
	time           string
	endDate        string
	endTime        string
	project        string
	category       string
	priority       string
	tags           []string
	reminders      []string
	pinned         bool
	url            string
	clearDeadline  bool
	clearDate      bool
	clearTime      bool
	clearCategory  bool
	clearTags      bool
	clearReminders bool
	clearURL       bool
	repeatJSON     string
	repeatLunar    string

	checklistItems []string
	checklistJSON  string
	parent         string
	kanbanStatus   string
	sortOrder      int
	taskTimezone   string
	allDay         bool

	clearParent bool
	clearKanban bool
	clearAllDay bool
}

func newTaskCommand(app *App) *cobra.Command {
	command := &cobra.Command{
		Use:   "task",
		Short: "创建、查询和修改任务",
	}
	command.AddCommand(
		newTaskAddCommand(app),
		newTaskListCommand(app),
		newTaskShowCommand(app),
		newTaskEditCommand(app),
		newTaskDoneCommand(app),
		newTaskMoveCommand(app),
		newTaskDeleteCommand(app),
		newTaskRestoreCommand(app),
		newTaskPurgeCommand(app),
		newTaskBatchRescheduleCommand(app),
		newTaskBatchMoveCommand(app),
	)
	return command
}

func newTaskAddCommand(app *App) *cobra.Command {
	var flags taskFlags
	var dryRun bool
	var idempotencyKey string
	command := &cobra.Command{
		Use:   "add [自然语言文本]",
		Short: "新增任务",
		Long:  "自然语言模式会交给服务端解析；结构化模式使用明确的日期、时间、清单和分类参数。两种模式不能混用。",
		Args:  cobra.MaximumNArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			text := ""
			if len(args) == 1 {
				text = strings.TrimSpace(args[0])
			}
			if text != "" && hasStructuredAddFlags(cmd) {
				return NewUsageError("自然语言文本不能和结构化参数混用；请只使用其中一种模式。")
			}
			if text != "" {
				client, err := app.Client("task.add")
				if err != nil {
					return err
				}
				var response api.AgentResponse
				err = client.Post(cmd.Context(), "/v1/agent/commands", map[string]any{
					"text": text, "timezone": app.Timezone(), "dryRun": dryRun,
					"idempotencyKey": idempotencyKey,
				}, idempotencyKey, &response)
				if err != nil {
					return err
				}
				return printAgentResult(app, response)
			}
			if flags.title == "" {
				return NewUsageError("结构化模式需要 --title。")
			}
			payload := map[string]any{
				"title": flags.title, "note": flags.note, "projectId": flags.project,
				"priority": defaultString(flags.priority, "none"), "tagNames": flags.tags,
				"reminderTimes": flags.reminders,
			}
			if flags.date != "" {
				payload["dueDate"] = flags.date
			}
			if flags.deadline != "" {
				payload["deadlineDate"] = flags.deadline
			}
			if flags.time != "" {
				payload["dueTime"] = flags.time
			}
			if flags.endDate != "" {
				payload["endDate"] = flags.endDate
			}
			if flags.endTime != "" {
				payload["endTime"] = flags.endTime
			}
			if flags.category != "" {
				payload["categoryId"] = flags.category
			}
			if flags.url != "" {
				payload["url"] = flags.url
			}
			if flags.pinned {
				payload["pinned"] = true
			}
			if err := applyAddFieldFlags(cmd, &flags, payload); err != nil {
				return err
			}
			if flags.repeatLunar != "" {
				repeat, dueDate, err := lunarRepeatForAdd(app, flags.repeatLunar, flags.date)
				if err != nil {
					return err
				}
				payload["dueDate"] = dueDate
				payload["repeat"] = repeat
			}
			if dryRun {
				// Client-side preview only for structured input; natural-language
				// dryRun is evaluated by the server parser.
				result := map[string]any{"dryRun": true, "request": payload,
					"message": "客户端预览，未提交服务端"}
				if app.JSONOutput() {
					app.PrintJSON(result)
				} else {
					fmt.Fprintln(app.Out, "客户端预览，未提交服务端：")
					app.Print(payload)
				}
				return nil
			}
			client, err := app.Client("task.add")
			if err != nil {
				return err
			}
			var response api.TaskResponse
			if err := client.Post(cmd.Context(), "/v1/tasks", payload, idempotencyKey, &response); err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			return printTask(app, response.Task)
		},
	}
	addTaskFlags(command, &flags)
	command.Flags().BoolVar(&dryRun, "dry-run", false, "只预览，不写入")
	command.Flags().StringVar(&idempotencyKey, "idempotency-key", "", "幂等键；网络重试时复用")
	return command
}

func newTaskListCommand(app *App) *cobra.Command {
	var from, to, project, category, query, status string
	var completed bool
	var limit int
	command := &cobra.Command{
		Use:   "list",
		Short: "列出任务和外部只读日程",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			if status != "" && status != "open" && status != "completed" && status != "all" && status != "deleted" {
				return NewUsageError("--status 只能是 open、completed、deleted 或 all")
			}
			if limit < 1 || limit > 1000 {
				return NewUsageError("--limit 必须在 1 到 1000 之间")
			}
			client, err := app.Client("task.list")
			if err != nil {
				return err
			}
			includeExternal := status == "all" && !completed && project == "" && category == ""
			requestLimit := limit
			// External events are only meaningful for an unfiltered listing, and
			// the task page must cover the same window before the client trims it.
			if includeExternal && requestLimit < 1000 {
				requestLimit = 1000
			}
			filters := url.Values{}
			setIf(filters, "from", from)
			setIf(filters, "to", to)
			setIf(filters, "projectId", project)
			setIf(filters, "categoryId", category)
			setIf(filters, "q", query)
			filters.Set("limit", fmt.Sprint(requestLimit))
			if status == "deleted" {
				filters.Set("deleted", "true")
			} else if completed || status == "completed" {
				filters.Set("completed", "true")
			} else if status == "open" {
				filters.Set("completed", "false")
			}
			var response api.TaskList
			if err := client.Get(cmd.Context(), "/v1/tasks", filters, &response); err != nil {
				return err
			}
			if includeExternal {
				events, meta, externalErr := fetchExternalEvents(
					cmd.Context(), client, from, to, query, limit)
				response.ExternalEvents = events
				response.External = meta
				if externalErr != nil {
					// Auth failures are fatal; anything else degrades to a warning
					// so a broken calendar feed never hides the task list.
					var apiErr *api.APIError
					if errors.As(externalErr, &apiErr) &&
						(apiErr.Status == 401 || apiErr.Status == 403) {
						return externalErr
					}
					response.Warnings = append(response.Warnings, meta.Reason)
					app.Warn(meta.Reason)
				}
			} else {
				response.ExternalEvents = []api.ExternalEvent{}
				response.External = api.ExternalMeta{
					Status:   "not_included",
					ReadOnly: true,
					Reason:   "当前状态、清单或分类筛选不包含外部日程。",
				}
			}
			if len(response.Tasks) > limit {
				response.Tasks = response.Tasks[:limit]
				response.Truncated = true
			}
			if response.Truncated {
				app.Warn(fmt.Sprintf("任务结果已达到 limit=%d，可能还有未显示任务。", limit))
			} else if len(response.Tasks) == requestLimit {
				app.Warn(fmt.Sprintf("任务结果达到 %d 条，可能还有未显示任务。", requestLimit))
			}
			if response.External.Truncated {
				app.Warn(fmt.Sprintf("外部日程结果已达到 limit=%d，可能还有未显示日程。", limit))
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			return printTaskAndExternalTable(app, response.Tasks, response.ExternalEvents)
		},
	}
	command.Flags().StringVar(&from, "from", "", "开始日期 YYYY-MM-DD")
	command.Flags().StringVar(&to, "to", "", "结束日期 YYYY-MM-DD")
	command.Flags().StringVar(&project, "project", "", "清单 ID")
	command.Flags().StringVar(&category, "category", "", "分类 ID")
	command.Flags().StringVarP(&query, "query", "q", "", "搜索标题和备注")
	command.Flags().StringVar(&status, "status", "all", "状态：open、completed 或 all")
	command.Flags().BoolVar(&completed, "completed", false, "只显示已完成任务（兼容参数）")
	command.Flags().IntVar(&limit, "limit", 100, "最多返回数量")
	return command
}

func newTaskShowCommand(app *App) *cobra.Command {
	return &cobra.Command{
		Use:   "show <任务 ID>",
		Short: "查看任务详情",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			client, err := app.Client("task.show")
			if err != nil {
				return err
			}
			task, err := resolveTask(cmd.Context(), client, args[0])
			if err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(task)
				return nil
			}
			printTaskDetail(app, task)
			return nil
		},
	}
}

func newTaskEditCommand(app *App) *cobra.Command {
	var flags taskFlags
	command := &cobra.Command{
		Use:   "edit <任务 ID>",
		Short: "修改任务详情",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			if err := validateEditFieldFlags(cmd, &flags); err != nil {
				return err
			}
			client, err := app.Client("task.edit")
			if err != nil {
				return err
			}
			current, err := resolveTask(cmd.Context(), client, args[0])
			if err != nil {
				return err
			}
			// PATCH is presence-based: only fields whose flags changed are sent.
			// version is the concurrency guard, so a task edited on another device
			// after this read fails with CONFLICT instead of losing that edit.
			patch := map[string]any{"version": current.Version}
			changed := false
			if flags.clearDate && repeatType(current.Repeat) == "yearly_lunar" {
				// A lunar repeat needs an anchor date. This check runs before new repeat
				// flags are applied, so clearing the date is rejected while the current
				// rule is yearly_lunar; change the rule first.
				return NewUsageError("任务使用农历重复；清除日期前请先更换重复规则")
			}
			setPatchString(cmd, patch, "title", flags.title, &changed)
			setPatchString(cmd, patch, "note", flags.note, &changed)
			setPatchString(cmd, patch, "deadlineDate", flags.deadline, &changed)
			setPatchString(cmd, patch, "dueDate", flags.date, &changed)
			setPatchString(cmd, patch, "dueTime", flags.time, &changed)
			setPatchString(cmd, patch, "endDate", flags.endDate, &changed)
			setPatchString(cmd, patch, "endTime", flags.endTime, &changed)
			setPatchString(cmd, patch, "projectId", flags.project, &changed)
			setPatchString(cmd, patch, "categoryId", flags.category, &changed)
			setPatchString(cmd, patch, "priority", flags.priority, &changed)
			setPatchString(cmd, patch, "url", flags.url, &changed)
			if flags.clearDate {
				patch["dueDate"] = nil
				changed = true
			}
			if flags.clearDeadline {
				patch["deadlineDate"] = nil
				changed = true
			}
			if flags.clearTime {
				patch["dueTime"] = nil
				changed = true
			}
			if flags.clearCategory {
				patch["categoryId"] = nil
				changed = true
			}
			if flags.clearURL {
				patch["url"] = nil
				changed = true
			}
			if err := applyEditFieldFlags(cmd, &flags, patch, &changed); err != nil {
				return err
			}
			if cmd.Flags().Changed("pinned") {
				patch["pinned"] = flags.pinned
				changed = true
			}
			if cmd.Flags().Changed("tag") {
				patch["tagNames"] = flags.tags
				changed = true
			}
			if flags.clearTags {
				patch["tagNames"] = []string{}
				changed = true
			}
			if cmd.Flags().Changed("reminder") {
				patch["reminderTimes"] = flags.reminders
				changed = true
			}
			if flags.clearReminders {
				patch["reminderTimes"] = []string{}
				changed = true
			}
			if flags.repeatLunar != "" {
				if flags.repeatJSON != "" {
					return NewUsageError("--repeat-lunar 与 --repeat-json 不能同时使用")
				}
				if flags.clearDate {
					return NewUsageError("--clear-date 与 --repeat-lunar 不能同时使用")
				}
				month, day, err := parseRepeatLunar(flags.repeatLunar)
				if err != nil {
					return err
				}
				lunarLeap := false
				if cmd.Flags().Changed("date") {
					leap, err := validateLunarDate(flags.date, month, day)
					if err != nil {
						return err
					}
					lunarLeap = leap
				} else {
					if current.DueDate == nil || *current.DueDate == "" {
						return NewUsageError("任务当前没有日期；使用 --repeat-lunar 时请同时传 --date")
					}
					leap, err := validateLunarDate(*current.DueDate, month, day)
					if err != nil {
						return NewUsageError(fmt.Sprintf(
							"任务当前日期 %s 与 --repeat-lunar %02d-%02d 不一致；请同时传 --date",
							*current.DueDate, month, day))
					}
					lunarLeap = leap
				}
				repeat, err := lunarRepeatJSON(month, day, lunarLeap)
				if err != nil {
					return err
				}
				patch["repeat"] = repeat
				changed = true
			}
			if flags.repeatJSON != "" {
				if !json.Valid([]byte(flags.repeatJSON)) {
					return NewUsageError("--repeat-json 不是合法 JSON")
				}
				patch["repeat"] = json.RawMessage(flags.repeatJSON)
				changed = true
			}
			if cmd.Flags().Changed("date") && flags.repeatLunar == "" && flags.repeatJSON == "" {
				// Yearly repeats are anchored to the date; moving the date keeps
				// the rule pointing at the new day instead of the old month/day.
				if repeat, ok := syncRepeatAnchor(current.Repeat, flags.date); ok {
					patch["repeat"] = repeat
					changed = true
				}
			}
			if !changed {
				return NewUsageError("没有提供需要修改的字段")
			}
			var response api.TaskResponse
			if err := client.Patch(cmd.Context(), "/v1/tasks/"+url.PathEscape(current.ID), patch, &response); err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			return printTask(app, response.Task)
		},
	}
	addTaskFlags(command, &flags)
	command.Flags().BoolVar(&flags.clearDate, "clear-date", false, "清除日期")
	command.Flags().BoolVar(&flags.clearDeadline, "clear-deadline", false, "清除截止日期")
	command.Flags().BoolVar(&flags.clearTime, "clear-time", false, "清除时间")
	command.Flags().BoolVar(&flags.clearCategory, "clear-category", false, "清除分类")
	command.Flags().BoolVar(&flags.clearTags, "clear-tags", false, "清除全部标签")
	command.Flags().BoolVar(&flags.clearReminders, "clear-reminders", false, "清除全部提醒")
	command.Flags().BoolVar(&flags.clearURL, "clear-url", false, "清除链接")
	command.Flags().BoolVar(&flags.clearParent, "clear-parent", false, "清除父任务")
	command.Flags().BoolVar(&flags.clearKanban, "clear-kanban-status", false, "清除看板状态")
	command.Flags().BoolVar(&flags.clearAllDay, "clear-all-day", false, "取消全天")
	command.Flags().StringVar(&flags.repeatJSON, "repeat-json", "", "高级：重复规则 JSON")
	return command
}

func newTaskDoneCommand(app *App) *cobra.Command {
	var undo bool
	command := &cobra.Command{
		Use:   "done <任务 ID>",
		Short: "完成任务或撤销完成",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			client, err := app.Client("task.done")
			if err != nil {
				return err
			}
			current, err := resolveTask(cmd.Context(), client, args[0])
			if err != nil {
				return err
			}
			var response api.TaskResponse
			if err := client.Post(cmd.Context(), "/v1/tasks/"+url.PathEscape(current.ID)+"/complete", map[string]any{
				"completed": !undo, "version": current.Version,
			}, "", &response); err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			state := "已完成"
			if undo {
				state = "已恢复"
			}
			fmt.Fprintf(app.Out, "%s：%s\n", state, response.Task.Title)
			return nil
		},
	}
	command.Flags().BoolVar(&undo, "undo", false, "恢复为未完成")
	return command
}

func newTaskMoveCommand(app *App) *cobra.Command {
	return &cobra.Command{
		Use:   "move <任务 ID> <清单 ID>",
		Short: "移动任务到清单",
		Args:  cobra.ExactArgs(2),
		RunE: func(cmd *cobra.Command, args []string) error {
			client, err := app.Client("task.move")
			if err != nil {
				return err
			}
			current, err := resolveTask(cmd.Context(), client, args[0])
			if err != nil {
				return err
			}
			var response api.TaskResponse
			if err := client.Post(cmd.Context(), "/v1/tasks/"+url.PathEscape(current.ID)+"/move", map[string]any{
				"projectId": args[1], "version": current.Version,
			}, "", &response); err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(response)
				return nil
			}
			fmt.Fprintf(app.Out, "已移动：%s → %s\n", response.Task.Title, response.Task.ProjectID)
			return nil
		},
	}
}

func newTaskDeleteCommand(app *App) *cobra.Command {
	var yes bool
	command := &cobra.Command{
		Use:   "delete <任务 ID>",
		Short: "软删除任务",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			if !yes {
				return NewUsageError("软删除需要显式传入 --yes")
			}
			client, err := app.Client("task.delete")
			if err != nil {
				return err
			}
			current, err := resolveTask(cmd.Context(), client, args[0])
			if err != nil {
				return err
			}
			if err := client.Delete(cmd.Context(), "/v1/tasks/"+url.PathEscape(current.ID),
				url.Values{"version": {fmt.Sprint(current.Version)}}); err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(map[string]any{"deleted": current.ID})
			} else {
				fmt.Fprintf(app.Out, "已删除：%s\n", current.ID)
			}
			return nil
		},
	}
	command.Flags().BoolVar(&yes, "yes", false, "确认删除")
	return command
}

func addTaskFlags(command *cobra.Command, flags *taskFlags) {
	command.Flags().StringVar(&flags.title, "title", "", "任务标题")
	command.Flags().StringVar(&flags.note, "note", "", "备注")
	command.Flags().StringVar(&flags.deadline, "deadline", "", "截止日期 YYYY-MM-DD")
	command.Flags().StringVar(&flags.date, "date", "", "开始日期 YYYY-MM-DD")
	command.Flags().StringVar(&flags.time, "time", "", "开始时间 HH:mm")
	command.Flags().StringVar(&flags.endDate, "end-date", "", "结束日期")
	command.Flags().StringVar(&flags.endTime, "end-time", "", "结束时间")
	command.Flags().StringVar(&flags.project, "project", "inbox", "清单 ID")
	command.Flags().StringVar(&flags.category, "category", "", "分类 ID")
	command.Flags().StringVar(&flags.priority, "priority", "none", "优先级：none/low/medium/high")
	command.Flags().StringSliceVar(&flags.tags, "tag", nil, "标签名称，可重复")
	command.Flags().StringSliceVar(&flags.reminders, "reminder", nil, "提醒时间 HH:mm，可重复")
	command.Flags().BoolVar(&flags.pinned, "pinned", false, "是否置顶")
	command.Flags().StringVar(&flags.url, "url", "", "网页链接")
	command.Flags().StringVar(&flags.repeatLunar, "repeat-lunar", "", "农历重复 MM-DD，例如 11-05")
	command.Flags().StringArrayVar(&flags.checklistItems, "checklist-item", nil, "清单项标题，可重复；全部为未完成")
	command.Flags().StringVar(&flags.checklistJSON, "checklist-json", "", "高级：清单项 JSON 数组")
	command.Flags().StringVar(&flags.parent, "parent", "", "父任务 ID")
	command.Flags().StringVar(&flags.kanbanStatus, "kanban-status", "", "看板状态值")
	command.Flags().IntVar(&flags.sortOrder, "sort-order", 0, "清单内手动排序，非负整数")
	command.Flags().StringVar(&flags.taskTimezone, "task-timezone", "", "任务级 IANA 时区，例如 Asia/Shanghai")
	command.Flags().BoolVar(&flags.allDay, "all-day", false, "是否全天")
}

func hasStructuredAddFlags(cmd *cobra.Command) bool {
	for _, name := range []string{
		"title", "note", "deadline", "date", "time", "end-date", "end-time", "project",
		"category", "priority", "tag", "reminder", "pinned", "url", "repeat-lunar",
		"checklist-item", "checklist-json", "parent", "kanban-status", "sort-order",
		"task-timezone", "all-day",
	} {
		if cmd.Flags().Changed(name) {
			return true
		}
	}
	return false
}

// readOnlyExternalTaskError rejects task commands aimed at read-only external events.
func readOnlyExternalTaskError() error {
	return NewError("READ_ONLY_EXTERNAL_EVENT", 2, fmt.Errorf(
		"外部日程只读，不能作为任务操作；请用 qinghui calendar events 查看"))
}

func resolveTask(ctx context.Context, client *api.Client, value string) (api.Task, error) {
	id := strings.TrimSpace(value)
	if id == "" {
		return api.Task{}, NewUsageError("任务 ID 不能为空")
	}
	// External events share list positions but are not tasks; reject their
	// synthetic ID prefix before any task endpoint call.
	if strings.HasPrefix(id, "external::") {
		return api.Task{}, readOnlyExternalTaskError()
	}
	// Full IDs can be fetched directly; short prefixes fall back to scanning the
	// list because the server has no prefix-search endpoint.
	if len(id) >= 16 {
		var response api.TaskResponse
		err := client.Get(ctx, "/v1/tasks/"+url.PathEscape(id), nil, &response)
		if err == nil {
			return response.Task, nil
		}
		var apiErr *api.APIError
		if !errors.As(err, &apiErr) || apiErr.Status != 404 {
			return api.Task{}, err
		}
	}
	var response api.TaskList
	if err := client.Get(ctx, "/v1/tasks", url.Values{"limit": {"1000"}}, &response); err != nil {
		return api.Task{}, err
	}
	var matches []api.Task
	for _, task := range response.Tasks {
		if strings.HasPrefix(task.ID, id) {
			matches = append(matches, task)
		}
	}
	if len(matches) == 0 {
		return api.Task{}, NewError("NOT_FOUND", 4, fmt.Errorf("没有找到任务：%s", id))
	}
	if len(matches) > 1 {
		return api.Task{}, NewError("AMBIGUOUS_TASK", 2, fmt.Errorf(
			"任务前缀不唯一：%s；候选：%s", id, taskIDs(matches, 5)))
	}
	return matches[0], nil
}

func taskIDs(tasks []api.Task, limit int) string {
	result := make([]string, 0, min(len(tasks), limit))
	for _, task := range tasks {
		if len(result) >= limit {
			break
		}
		result = append(result, task.ID[:min(12, len(task.ID))])
	}
	return strings.Join(result, ", ")
}

func repeatType(raw json.RawMessage) string {
	if len(raw) == 0 {
		return ""
	}
	var config map[string]any
	if json.Unmarshal(raw, &config) != nil {
		return ""
	}
	value, _ := config["type"].(string)
	return value
}

func syncRepeatAnchor(raw json.RawMessage, date string) (json.RawMessage, bool) {
	if len(raw) == 0 {
		return nil, false
	}
	var config map[string]any
	if json.Unmarshal(raw, &config) != nil || config["enabled"] != true {
		return nil, false
	}
	parsed, err := time.Parse("2006-01-02", date)
	if err != nil {
		return nil, false
	}
	switch config["type"] {
	case "yearly":
		config["months"] = []int{int(parsed.Month())}
		config["monthDays"] = []int{parsed.Day()}
	case "yearly_lunar":
		converted, ok := lunar.SolarToLunar(parsed)
		if !ok {
			return nil, false
		}
		config["lunarMonth"] = converted.Month
		config["lunarDay"] = converted.Day
		config["lunarLeap"] = converted.IsLeapMonth
	default:
		return nil, false
	}
	encoded, err := json.Marshal(config)
	if err != nil {
		return nil, false
	}
	return json.RawMessage(encoded), true
}

func lunarRepeatForAdd(app *App, value, date string) (json.RawMessage, string, error) {
	month, day, err := parseRepeatLunar(value)
	if err != nil {
		return nil, "", err
	}
	dueDate := date
	lunarLeap := false
	if dueDate != "" {
		leap, err := validateLunarDate(dueDate, month, day)
		if err != nil {
			return nil, "", err
		}
		lunarLeap = leap
	} else {
		location, err := time.LoadLocation(app.Timezone())
		if err != nil {
			return nil, "", NewUsageError("无效时区：" + app.Timezone())
		}
		next, ok := lunar.NextLunarDate(month, day, false, time.Now().In(location))
		if !ok {
			return nil, "", NewUsageError("无法计算农历重复日期")
		}
		dueDate = next.Format("2006-01-02")
	}
	repeat, err := lunarRepeatJSON(month, day, lunarLeap)
	if err != nil {
		return nil, "", err
	}
	return repeat, dueDate, nil
}

func parseRepeatLunar(value string) (int, int, error) {
	parts := strings.Split(strings.TrimSpace(value), "-")
	if len(parts) != 2 {
		return 0, 0, NewUsageError("--repeat-lunar 必须是 MM-DD，例如 11-05")
	}
	month, monthErr := strconv.Atoi(parts[0])
	day, dayErr := strconv.Atoi(parts[1])
	if monthErr != nil || dayErr != nil {
		return 0, 0, NewUsageError("--repeat-lunar 必须是 MM-DD，例如 11-05")
	}
	if month < 1 || month > 12 || day < 1 || day > 30 {
		return 0, 0, NewUsageError("--repeat-lunar 月份需在 1–12，日期需在 1–30")
	}
	return month, day, nil
}

func validateLunarDate(value string, month, day int) (bool, error) {
	parsed, err := time.Parse("2006-01-02", value)
	if err != nil {
		return false, NewUsageError("--date 必须是 YYYY-MM-DD")
	}
	converted, ok := lunar.SolarToLunar(parsed)
	if !ok {
		return false, NewUsageError("--date 超出农历支持范围（1900-01-31 至 2100-12-31）")
	}
	if converted.Month != month || converted.Day != day {
		leap := ""
		if converted.IsLeapMonth {
			leap = "闰"
		}
		return false, NewUsageError(fmt.Sprintf(
			"--date %s 对应农历%s%d月%d日，与 --repeat-lunar %02d-%02d 不一致",
			value, leap, converted.Month, converted.Day, month, day))
	}
	return converted.IsLeapMonth, nil
}

func lunarRepeatJSON(month, day int, lunarLeap bool) (json.RawMessage, error) {
	encoded, err := json.Marshal(map[string]any{
		"enabled": true, "type": "yearly_lunar", "interval": 1,
		"lunarMonth": month, "lunarDay": day, "lunarLeap": lunarLeap, "endType": "never",
	})
	if err != nil {
		return nil, NewError("INTERNAL", 1, err)
	}
	return json.RawMessage(encoded), nil
}

func setPatchString(cmd *cobra.Command, patch map[string]any, key, value string, changed *bool) {
	if cmd.Flags().Changed(strings.ReplaceAll(key, "Id", "")) ||
		(key == "deadlineDate" && cmd.Flags().Changed("deadline")) ||
		(key == "dueDate" && cmd.Flags().Changed("date")) ||
		(key == "dueTime" && cmd.Flags().Changed("time")) ||
		(key == "endDate" && cmd.Flags().Changed("end-date")) ||
		(key == "endTime" && cmd.Flags().Changed("end-time")) ||
		(key == "projectId" && cmd.Flags().Changed("project")) ||
		(key == "categoryId" && cmd.Flags().Changed("category")) {
		patch[key] = value
		*changed = true
	}
}

func printTask(app *App, task api.Task) error {
	if app.JSONOutput() {
		app.PrintJSON(task)
		return nil
	}
	fmt.Fprintf(app.Out, "已保存：%s\nID：%s\n", task.Title, task.ID)
	printTaskDetail(app, task)
	return nil
}

func printTaskDetail(app *App, task api.Task) {
	fmt.Fprintf(app.Out, "标题：%s\n", task.Title)
	fmt.Fprintf(app.Out, "状态：%s\n", task.Status)
	fmt.Fprintf(app.Out, "清单：%s\n", task.ProjectID)
	if task.CategoryID != nil {
		fmt.Fprintf(app.Out, "分类：%s\n", *task.CategoryID)
	}
	if task.DeadlineDate != nil {
		fmt.Fprintf(app.Out, "截止：%s\n", pointerValue(task.DeadlineDate))
	}
	if task.DueDate != nil || task.DueTime != nil {
		fmt.Fprintf(app.Out, "日期：%s %s\n", pointerValue(task.DueDate), pointerValue(task.DueTime))
	}
	if task.Note != "" {
		fmt.Fprintf(app.Out, "备注：%s\n", task.Note)
	}
}

func printAgentResult(app *App, response api.AgentResponse) error {
	if app.JSONOutput() {
		// Agents read the full envelope: command, parsed fields, task, replayed
		// and warnings. Compact text output is for people.
		app.PrintJSON(response)
		return nil
	}
	fmt.Fprintln(app.Out, response.Confirmation)
	return nil
}

func printTaskTable(app *App, tasks []api.Task) error {
	if len(tasks) == 0 {
		if !app.JSONOutput() {
			fmt.Fprintln(app.Out, "没有任务")
		}
		return nil
	}
	writer := tabwriter.NewWriter(app.Out, 0, 4, 2, ' ', 0)
	fmt.Fprintln(writer, "ID\t日期\t时间\t状态\t清单\t标题")
	for _, task := range tasks {
		state := "待办"
		if task.Completed {
			state = "完成"
		}
		fmt.Fprintf(writer, "%s\t%s\t%s\t%s\t%s\t%s\n",
			shortID(task.ID), pointerValue(task.DueDate), pointerValue(task.DueTime),
			state, task.ProjectID, task.Title)
	}
	return writer.Flush()
}

func shortID(value string) string {
	if len(value) > 8 {
		return value[:8]
	}
	return value
}

func pointerValue(value *string) string {
	if value == nil || *value == "" {
		return "-"
	}
	return *value
}

func setIf(values url.Values, key, value string) {
	if strings.TrimSpace(value) != "" {
		values.Set(key, value)
	}
}

func defaultString(value, fallback string) string {
	if value == "" {
		return fallback
	}
	return value
}

func min(a, b int) int {
	if a < b {
		return a
	}
	return b
}
