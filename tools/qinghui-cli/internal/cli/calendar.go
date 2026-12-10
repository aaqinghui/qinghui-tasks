package cli

import (
	"context"
	"errors"
	"fmt"
	"net/url"
	"strings"
	"text/tabwriter"
	"time"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/api"
	"github.com/spf13/cobra"
)

func newCalendarCommand(app *App) *cobra.Command {
	command := &cobra.Command{
		Use:   "calendar",
		Short: "查询外部日历日程（只读）",
		Long: "查询已订阅的 ICS、WebCal 或 CalDAV 外部日历中的只读日程。" +
			"外部日程不属于任务，不能通过任务命令修改、完成或删除。",
	}
	command.AddCommand(newCalendarEventsCommand(app))
	return command
}

func newCalendarEventsCommand(app *App) *cobra.Command {
	var from, to, query string
	var limit int
	command := &cobra.Command{
		Use:   "events",
		Short: "列出外部日历日程（只读）",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			if limit < 1 || limit > 1000 {
				return NewUsageError("--limit 必须在 1 到 1000 之间")
			}
			if len(query) > 200 {
				return NewUsageError("--query 不能超过 200 个字符")
			}
			from, to, err := resolveCalendarWindow(from, to)
			if err != nil {
				return err
			}
			client, err := app.Client("calendar.events")
			if err != nil {
				return err
			}
			filters := url.Values{}
			setIf(filters, "from", from)
			setIf(filters, "to", to)
			var response api.ExternalEventList
			if err := client.Get(cmd.Context(), "/v1/external-events", filters, &response); err != nil {
				return err
			}
			events := filterExternalEvents(response.Events, query)
			total := len(events)
			truncated := total > limit
			if truncated {
				events = events[:limit]
				app.Warn(fmt.Sprintf("结果已达到 limit=%d，可能还有未显示的日程。", limit))
			}
			events = markExternalEventIDs(events)
			if app.JSONOutput() {
				app.PrintJSON(calendarEventsOutput{
					Events:    events,
					From:      response.From,
					To:        response.To,
					Truncated: truncated,
					Total:     total,
				})
				return nil
			}
			return printExternalEventTable(app, events)
		},
	}
	command.Flags().StringVar(&from, "from", "", "开始日期 YYYY-MM-DD；默认服务器前 30 天")
	command.Flags().StringVar(&to, "to", "", "结束日期 YYYY-MM-DD；默认服务器后 90 天")
	command.Flags().StringVarP(&query, "query", "q", "", "按标题、地点、说明或来源筛选")
	command.Flags().IntVar(&limit, "limit", 100, "最多返回数量")
	return command
}

type calendarEventsOutput struct {
	Events    []api.ExternalEvent `json:"events"`
	From      string              `json:"from"`
	To        string              `json:"to"`
	Truncated bool                `json:"truncated"`
	Total     int                 `json:"total"`
}

func resolveCalendarWindow(from, to string) (string, string, error) {
	// A one-sided range is completed with the server defaults (30 days back, 90
	// days forward) so the printed from/to matches what was queried.
	from = strings.TrimSpace(from)
	to = strings.TrimSpace(to)
	if from == "" && to == "" {
		return "", "", nil
	}
	if from != "" {
		parsed, err := time.Parse("2006-01-02", from)
		if err != nil {
			return "", "", NewUsageError("--from 必须是 YYYY-MM-DD")
		}
		if to == "" {
			to = parsed.AddDate(0, 0, 90).Format("2006-01-02")
		}
	}
	if to != "" {
		parsed, err := time.Parse("2006-01-02", to)
		if err != nil {
			return "", "", NewUsageError("--to 必须是 YYYY-MM-DD")
		}
		if from == "" {
			from = parsed.AddDate(0, 0, -30).Format("2006-01-02")
		}
	}
	if from > to {
		return "", "", NewUsageError("--from 不能晚于 --to")
	}
	return from, to, nil
}

func filterExternalEvents(events []api.ExternalEvent, query string) []api.ExternalEvent {
	needle := strings.ToLower(strings.TrimSpace(query))
	if needle == "" {
		return events
	}
	filtered := make([]api.ExternalEvent, 0, len(events))
	for _, event := range events {
		if strings.Contains(strings.ToLower(event.Title), needle) ||
			strings.Contains(strings.ToLower(event.Description), needle) ||
			strings.Contains(strings.ToLower(event.Location), needle) ||
			strings.Contains(strings.ToLower(event.SourceName), needle) ||
			strings.Contains(strings.ToLower(event.CalendarName), needle) {
			filtered = append(filtered, event)
		}
	}
	return filtered
}

// fetchExternalEvents reads the server-side external calendar. Failure is reported through
// the returned metadata so task list still succeeds when the calendar is unavailable.
func fetchExternalEvents(
	ctx context.Context,
	client *api.Client,
	from, to, query string,
	limit int,
) ([]api.ExternalEvent, api.ExternalMeta, error) {
	meta := api.ExternalMeta{ReadOnly: true}
	filters := url.Values{}
	setIf(filters, "from", from)
	setIf(filters, "to", to)
	var response api.ExternalEventList
	if err := client.Get(ctx, "/v1/external-events", filters, &response); err != nil {
		var apiErr *api.APIError
		// A 404 means this server predates the external-events endpoint; report
		// "unsupported" and keep the task listing usable instead of failing.
		if errors.As(err, &apiErr) && apiErr.Status == 404 {
			meta.Status = "unsupported"
			meta.Reason = "服务器不支持外部日程查询，请升级服务器。"
		} else {
			meta.Status = "error"
			meta.Reason = "外部日历读取失败，本次结果只包含清辉任务。"
		}
		return []api.ExternalEvent{}, meta, err
	}
	events := filterExternalEvents(response.Events, query)
	meta.Status = "ok"
	meta.From = response.From
	meta.To = response.To
	meta.Available = true
	meta.Truncated = len(events) > limit
	if meta.Truncated {
		events = events[:limit]
	}
	events = markExternalEventIDs(events)
	if events == nil {
		events = []api.ExternalEvent{}
	}
	return events, meta, nil
}

func markExternalEventIDs(events []api.ExternalEvent) []api.ExternalEvent {
	for index := range events {
		// The "external::" prefix is how task commands recognize a calendar event
		// and refuse to write to it; keep the raw event ID after the prefix.
		if !strings.HasPrefix(events[index].ID, "external::") {
			events[index].ID = "external::" + events[index].ID
		}
		if strings.TrimSpace(events[index].Title) == "" {
			events[index].Title = "未命名日程"
		}
		events[index].ReadOnly = true
		events[index].Source = "external_calendar"
	}
	return events
}

func printTaskAndExternalTable(
	app *App,
	tasks []api.Task,
	events []api.ExternalEvent,
) error {
	if len(tasks) == 0 && len(events) == 0 {
		fmt.Fprintln(app.Out, "没有任务或外部日程")
		return nil
	}
	if len(tasks) > 0 {
		if err := printTaskTable(app, tasks); err != nil {
			return err
		}
	}
	if len(events) == 0 {
		return nil
	}
	if len(tasks) > 0 {
		fmt.Fprintln(app.Out)
	}
	fmt.Fprintln(app.Out, "外部日程（只读）")
	return printExternalEventTable(app, events)
}

func printExternalEventTable(app *App, events []api.ExternalEvent) error {
	if len(events) == 0 {
		fmt.Fprintln(app.Out, "没有外部日程")
		return nil
	}
	writer := tabwriter.NewWriter(app.Out, 0, 4, 2, ' ', 0)
	fmt.Fprintln(writer, "日期\t时间\t日程\t来源\t地点")
	for _, event := range events {
		fmt.Fprintf(writer, "%s\t%s\t%s\t%s\t%s\n",
			externalEventDate(event), externalEventTime(event), event.Title,
			externalEventSource(event), defaultString(event.Location, "-"))
	}
	return writer.Flush()
}

func externalEventDate(event api.ExternalEvent) string {
	if event.EndDate == "" || event.EndDate == event.StartDate {
		return event.StartDate
	}
	return event.StartDate + " 至 " + event.EndDate
}

func externalEventTime(event api.ExternalEvent) string {
	if event.AllDay {
		return "全天"
	}
	switch {
	case event.StartTime == "" && event.EndTime == "":
		return "-"
	case event.EndTime == "":
		return event.StartTime
	case event.StartTime == "":
		return "至 " + event.EndTime
	default:
		return event.StartTime + "-" + event.EndTime
	}
}

func externalEventSource(event api.ExternalEvent) string {
	if event.SourceName != "" {
		return event.SourceName
	}
	return defaultString(event.CalendarName, "外部日历")
}
