package cli

import (
	"encoding/json"
	"fmt"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/spf13/cobra"
)

type checklistPayloadItem struct {
	ID        string `json:"id,omitempty"`
	Title     string `json:"title"`
	Completed bool   `json:"completed"`
	SortOrder int    `json:"sortOrder,omitempty"`
}

// checklistFromFlags validates checklist input before any request is sent.
// --checklist-item and --checklist-json are mutually exclusive.
func checklistFromFlags(flags *taskFlags) ([]checklistPayloadItem, bool, error) {
	hasItems := len(flags.checklistItems) > 0
	hasJSON := strings.TrimSpace(flags.checklistJSON) != ""
	if hasItems && hasJSON {
		return nil, false, NewUsageError("--checklist-item 与 --checklist-json 不能同时使用")
	}
	if hasJSON {
		raw := strings.TrimSpace(flags.checklistJSON)
		if raw == "" || raw[0] != '[' {
			return nil, false, NewUsageError("--checklist-json 必须是 JSON 数组")
		}
		var items []checklistPayloadItem
		if err := json.Unmarshal([]byte(raw), &items); err != nil {
			return nil, false, NewUsageError("--checklist-json 不是合法的清单项数组")
		}
		seen := map[string]bool{}
		for index := range items {
			items[index].Title = strings.TrimSpace(items[index].Title)
			items[index].ID = strings.TrimSpace(items[index].ID)
			if items[index].Title == "" {
				return nil, false, NewUsageError("--checklist-json 的每个清单项都需要非空标题")
			}
			if utf8.RuneCountInString(items[index].Title) > 500 {
				return nil, false, NewUsageError("--checklist-json 的清单项标题不能超过 500 字")
			}
			if items[index].SortOrder < 0 {
				return nil, false, NewUsageError("--checklist-json 的 sortOrder 必须是非负整数")
			}
			if items[index].ID != "" {
				if seen[items[index].ID] {
					return nil, false, NewUsageError("--checklist-json 的清单项 id 不能重复")
				}
				seen[items[index].ID] = true
			}
		}
		if items == nil {
			items = []checklistPayloadItem{}
		}
		return items, true, nil
	}
	if !hasItems {
		return nil, false, nil
	}
	items := make([]checklistPayloadItem, 0, len(flags.checklistItems))
	for _, raw := range flags.checklistItems {
		title := strings.TrimSpace(raw)
		if title == "" {
			return nil, false, NewUsageError("--checklist-item 的标题不能为空")
		}
		if utf8.RuneCountInString(title) > 500 {
			return nil, false, NewUsageError("--checklist-item 的标题不能超过 500 字")
		}
		items = append(items, checklistPayloadItem{Title: title})
	}
	return items, true, nil
}

func validateTaskTimezone(value string) error {
	value = strings.TrimSpace(value)
	if value == "" {
		return NewUsageError("--task-timezone 不能为空")
	}
	if _, err := time.LoadLocation(value); err != nil {
		return NewUsageError("无效任务时区：" + value)
	}
	return nil
}

func applyAddFieldFlags(cmd *cobra.Command, flags *taskFlags, payload map[string]any) error {
	items, present, err := checklistFromFlags(flags)
	if err != nil {
		return err
	}
	if present {
		payload["checklistItems"] = items
	}
	if cmd.Flags().Changed("parent") {
		value := strings.TrimSpace(flags.parent)
		if value == "" {
			return NewUsageError("--parent 不能为空")
		}
		if strings.HasPrefix(value, "external::") {
			return NewError("READ_ONLY_EXTERNAL_EVENT", 2,
				fmt.Errorf("外部日程只读，不能作为父任务"))
		}
		payload["parentId"] = value
	}
	if cmd.Flags().Changed("kanban-status") {
		value := strings.TrimSpace(flags.kanbanStatus)
		if value == "" {
			return NewUsageError("--kanban-status 不能为空")
		}
		payload["kanbanColumnId"] = value
	}
	if cmd.Flags().Changed("sort-order") {
		if flags.sortOrder < 0 {
			return NewUsageError("--sort-order 必须是非负整数")
		}
		payload["sortOrder"] = flags.sortOrder
	}
	if cmd.Flags().Changed("task-timezone") {
		if err := validateTaskTimezone(flags.taskTimezone); err != nil {
			return err
		}
		payload["timezone"] = strings.TrimSpace(flags.taskTimezone)
	}
	if cmd.Flags().Changed("all-day") {
		payload["allDay"] = flags.allDay
	}
	return nil
}

// validateEditFieldFlags rejects invalid or conflicting edit flags before any
// network request, so usage errors stay local.
func validateEditFieldFlags(cmd *cobra.Command, flags *taskFlags) error {
	if _, _, err := checklistFromFlags(flags); err != nil {
		return err
	}
	parentChanged := cmd.Flags().Changed("parent")
	if parentChanged && flags.clearParent {
		return NewUsageError("--parent 与 --clear-parent 不能同时使用")
	}
	if parentChanged && strings.TrimSpace(flags.parent) == "" {
		return NewUsageError("--parent 不能为空；清除父任务请使用 --clear-parent")
	}
	if parentChanged && strings.HasPrefix(strings.TrimSpace(flags.parent), "external::") {
		return NewError("READ_ONLY_EXTERNAL_EVENT", 2,
			fmt.Errorf("外部日程只读，不能作为父任务"))
	}
	kanbanChanged := cmd.Flags().Changed("kanban-status")
	if kanbanChanged && flags.clearKanban {
		return NewUsageError("--kanban-status 与 --clear-kanban-status 不能同时使用")
	}
	if kanbanChanged && strings.TrimSpace(flags.kanbanStatus) == "" {
		return NewUsageError("--kanban-status 不能为空；清除看板状态请使用 --clear-kanban-status")
	}
	if cmd.Flags().Changed("sort-order") && flags.sortOrder < 0 {
		return NewUsageError("--sort-order 必须是非负整数")
	}
	if cmd.Flags().Changed("task-timezone") {
		if err := validateTaskTimezone(flags.taskTimezone); err != nil {
			return err
		}
	}
	if cmd.Flags().Changed("all-day") && flags.clearAllDay {
		return NewUsageError("--all-day 与 --clear-all-day 不能同时使用")
	}
	return nil
}

func applyEditFieldFlags(cmd *cobra.Command, flags *taskFlags, patch map[string]any, changed *bool) error {
	items, present, err := checklistFromFlags(flags)
	if err != nil {
		return err
	}
	if present {
		patch["checklistItems"] = items
		*changed = true
	}
	parentChanged := cmd.Flags().Changed("parent")
	if parentChanged && flags.clearParent {
		return NewUsageError("--parent 与 --clear-parent 不能同时使用")
	}
	if parentChanged {
		value := strings.TrimSpace(flags.parent)
		if value == "" {
			return NewUsageError("--parent 不能为空；清除父任务请使用 --clear-parent")
		}
		patch["parentId"] = value
		*changed = true
	}
	if flags.clearParent {
		patch["parentId"] = nil
		*changed = true
	}
	kanbanChanged := cmd.Flags().Changed("kanban-status")
	if kanbanChanged && flags.clearKanban {
		return NewUsageError("--kanban-status 与 --clear-kanban-status 不能同时使用")
	}
	if kanbanChanged {
		value := strings.TrimSpace(flags.kanbanStatus)
		if value == "" {
			return NewUsageError("--kanban-status 不能为空；清除看板状态请使用 --clear-kanban-status")
		}
		patch["kanbanColumnId"] = value
		*changed = true
	}
	if flags.clearKanban {
		patch["kanbanColumnId"] = nil
		*changed = true
	}
	if cmd.Flags().Changed("sort-order") {
		if flags.sortOrder < 0 {
			return NewUsageError("--sort-order 必须是非负整数")
		}
		patch["sortOrder"] = flags.sortOrder
		*changed = true
	}
	if cmd.Flags().Changed("task-timezone") {
		if err := validateTaskTimezone(flags.taskTimezone); err != nil {
			return err
		}
		patch["timezone"] = strings.TrimSpace(flags.taskTimezone)
		*changed = true
	}
	allDayChanged := cmd.Flags().Changed("all-day")
	if allDayChanged && flags.clearAllDay {
		return NewUsageError("--all-day 与 --clear-all-day 不能同时使用")
	}
	if allDayChanged {
		patch["allDay"] = flags.allDay
		*changed = true
	}
	if flags.clearAllDay {
		patch["allDay"] = false
		*changed = true
	}
	return nil
}
