// Package quickadd parses one line of Chinese natural language into a task
// draft: title, date, time, reminder, priority, tags and project. Parsing is
// deterministic and does no I/O; the server resolves project and tag names
// afterwards. Recognized tokens are removed from the title, and the first date
// token wins when a sentence contains several.
package quickadd

import (
	"fmt"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"
)

var (
	isoDate       = regexp.MustCompile(`(?m)(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})`)
	chineseDate   = regexp.MustCompile(`(?:(\d{4})年)?(\d{1,2})月(\d{1,2})[日号]?`)
	relativeDate  = regexp.MustCompile(`大后天|后天|明天|明早|今晚|今天`)
	relativeDays  = regexp.MustCompile(`(\d{1,3})\s*天后`)
	weekday       = regexp.MustCompile(`(下下|下|本|这)?(?:周|星期)([一二三四五六日天])`)
	clockTime     = regexp.MustCompile(`(?i)(上午|下午|晚上|中午|早上|早晨|凌晨)?\s*(\d{1,2})\s*[:：]\s*(\d{2})\s*(AM|PM)?`)
	chineseTime   = regexp.MustCompile(`(?i)(上午|下午|晚上|中午|早上|早晨|凌晨)?\s*(\d{1,2}|[一二两三四五六七八九十]+)\s*(?:点|时)(?:(半)|(\d{1,2})\s*分?)?\s*(AM|PM)?`)
	priorityToken = regexp.MustCompile(`(?i)!(高|中|低|p[123])`)
	tagToken      = regexp.MustCompile(`#([\p{L}\p{N}_-]{1,32})`)
	projectToken  = regexp.MustCompile(`@([\p{L}\p{N}_-]{1,60})`)
	advanceToken  = regexp.MustCompile(`提前\s*(半小时|半(?:个)?小时|(\d{1,3})\s*分钟|(\d{1,2})\s*(?:个)?小时)`)
)

// Parsed is the draft extracted from one line of text. Dates are YYYY-MM-DD and
// clocks are HH:mm in the caller's timezone; empty strings mean "not specified".
type Parsed struct {
	Title        string   `json:"title"`
	DueDate      string   `json:"dueDate,omitempty"`
	DueTime      string   `json:"dueTime,omitempty"`
	ReminderTime string   `json:"reminderTime,omitempty"`
	Priority     string   `json:"priority"`
	TagNames     []string `json:"tagNames"`
	ProjectName  string   `json:"projectName,omitempty"`
}

func (p Parsed) Confirmation() string {
	parts := []string{p.Title}
	if p.DueDate != "" {
		parts = append(parts, p.DueDate)
	}
	if p.DueTime != "" {
		parts = append(parts, p.DueTime)
	}
	if p.Priority != "" && p.Priority != "none" {
		parts = append(parts, p.Priority+" priority")
	}
	if p.ProjectName != "" {
		parts = append(parts, "@"+p.ProjectName)
	}
	for _, tag := range p.TagNames {
		parts = append(parts, "#"+tag)
	}
	return strings.Join(parts, " ")
}

// Parse extracts a task draft from text using timezone for relative dates
// ("tomorrow", "next Monday"). It returns an error only for an unknown timezone
// or a blank title; unmatched words stay in the title.
func Parse(text, timezone string, now time.Time) (Parsed, error) {
	loc, err := time.LoadLocation(timezone)
	if err != nil {
		return Parsed{}, err
	}
	localNow := now.In(loc)
	today := time.Date(localNow.Year(), localNow.Month(), localNow.Day(), 0, 0, 0, 0, loc)
	working := text
	var ranges [][2]int

	priority := "none"
	// Only the first priority token is honored; extra tokens stay in the title.
	if match := priorityToken.FindStringSubmatchIndex(working); match != nil {
		ranges = append(ranges, [2]int{match[0], match[1]})
		switch strings.ToLower(working[match[2]:match[3]]) {
		case "高", "p1":
			priority = "high"
		case "中", "p2":
			priority = "medium"
		case "低", "p3":
			priority = "low"
		}
	}

	var tags []string
	for _, match := range tagToken.FindAllStringSubmatchIndex(working, -1) {
		ranges = append(ranges, [2]int{match[0], match[1]})
		name := strings.TrimSpace(working[match[2]:match[3]])
		if name != "" && !containsFold(tags, name) {
			tags = append(tags, name)
		}
	}
	project := ""
	if match := projectToken.FindStringSubmatchIndex(working); match != nil {
		ranges = append(ranges, [2]int{match[0], match[1]})
		project = strings.TrimSpace(working[match[2]:match[3]])
	}
	working = removeRanges(working, ranges)

	// Priority, tag and project spans are collected once and removed together. Date and time
	// are matched and removed sequentially, then the advance token is matched on the remainder,
	// so each later match sees the shortened text.
	matchedDate, dateSpan := findDate(working, today)
	if dateSpan != nil {
		working = removeRanges(working, [][2]int{*dateSpan})
	}
	dueTime, timeSpan, periodHint := findTime(working)
	if timeSpan != nil {
		working = removeRanges(working, [][2]int{*timeSpan})
	}
	dueTime = resolveTime(dueTime, periodHint)

	reminder := ""
	if dueTime != "" {
		// Without an explicit advance token the reminder fires at the due time,
		// which is the parser's default for a task with a clock.
		if match := advanceToken.FindStringSubmatch(working); match != nil {
			index := advanceToken.FindStringIndex(working)
			working = removeRanges(working, [][2]int{{index[0], index[1]}})
			minutes := 30
			if match[2] != "" {
				minutes, _ = strconv.Atoi(match[2])
			} else if match[3] != "" {
				hours, _ := strconv.Atoi(match[3])
				minutes = hours * 60
			}
			reminder = shiftClock(dueTime, -minutes)
		} else {
			reminder = dueTime
		}
	}
	title := strings.Trim(strings.TrimSpace(working), ",，、;；:： ")
	title = regexp.MustCompile(`\s{2,}`).ReplaceAllString(title, " ")
	if title == "" {
		return Parsed{}, fmt.Errorf("task title must not be blank")
	}
	return Parsed{
		Title: title, DueDate: matchedDate, DueTime: dueTime, ReminderTime: reminder,
		Priority: priority, TagNames: tags, ProjectName: project,
	}, nil
}

func findDate(text string, today time.Time) (string, *[2]int) {
	type candidate struct {
		start int
		end   int
		date  time.Time
	}
	var candidates []candidate
	add := func(loc []int, value time.Time) {
		if len(loc) >= 2 {
			candidates = append(candidates, candidate{start: loc[0], end: loc[1], date: value})
		}
	}
	for _, loc := range isoDate.FindAllStringSubmatchIndex(text, -1) {
		year, _ := strconv.Atoi(text[loc[2]:loc[3]])
		month, _ := strconv.Atoi(text[loc[4]:loc[5]])
		day, _ := strconv.Atoi(text[loc[6]:loc[7]])
		add(loc, time.Date(year, time.Month(month), day, 0, 0, 0, 0, today.Location()))
	}
	for _, loc := range chineseDate.FindAllStringSubmatchIndex(text, -1) {
		year := today.Year()
		if loc[2] >= 0 {
			year, _ = strconv.Atoi(text[loc[2]:loc[3]])
		}
		month, _ := strconv.Atoi(text[loc[4]:loc[5]])
		day, _ := strconv.Atoi(text[loc[6]:loc[7]])
		value := time.Date(year, time.Month(month), day, 0, 0, 0, 0, today.Location())
		// A month/day without a year that is already more than a month in the
		// past means next year ("1月5日" said in December).
		if loc[2] < 0 && value.Before(today.AddDate(0, 0, -31)) {
			value = value.AddDate(1, 0, 0)
		}
		add(loc, value)
	}
	for _, loc := range relativeDate.FindAllStringIndex(text, -1) {
		word := text[loc[0]:loc[1]]
		offset := map[string]int{"今天": 0, "今晚": 0, "明天": 1, "明早": 1, "后天": 2, "大后天": 3}[word]
		add(loc, today.AddDate(0, 0, offset))
	}
	for _, loc := range relativeDays.FindAllStringSubmatchIndex(text, -1) {
		days, _ := strconv.Atoi(text[loc[2]:loc[3]])
		add(loc, today.AddDate(0, 0, days))
	}
	for _, loc := range weekday.FindAllStringSubmatchIndex(text, -1) {
		prefix := ""
		if loc[2] >= 0 {
			prefix = text[loc[2]:loc[3]]
		}
		day := map[string]int{"一": 1, "二": 2, "三": 3, "四": 4, "五": 5, "六": 6, "日": 7, "天": 7}[text[loc[4]:loc[5]]]
		mondayOffset := (int(today.Weekday()) + 6) % 7
		value := today.AddDate(0, 0, -mondayOffset+day-1)
		if prefix == "下" {
			value = value.AddDate(0, 0, 7)
		} else if prefix == "下下" {
			value = value.AddDate(0, 0, 14)
		} else if prefix == "" && value.Before(today) {
			// A bare weekday always means the next occurrence, never the past.
			value = value.AddDate(0, 0, 7)
		}
		add(loc, value)
	}
	if len(candidates) == 0 {
		return "", nil
	}
	best := candidates[0]
	for _, item := range candidates[1:] {
		// Earliest match wins so "明天 10月1日" keeps the relative date.
		if item.start < best.start {
			best = item
		}
	}
	span := [2]int{best.start, best.end}
	return best.date.Format("2006-01-02"), &span
}

func findTime(text string) (string, *[2]int, string) {
	if match := clockTime.FindStringSubmatchIndex(text); match != nil {
		period := ""
		if match[2] >= 0 {
			period = text[match[2]:match[3]]
		}
		hour := text[match[4]:match[5]]
		minute := text[match[6]:match[7]]
		ampm := ""
		if match[8] >= 0 {
			ampm = text[match[8]:match[9]]
		}
		return hour + ":" + minute, &[2]int{match[0], match[1]}, period + ampm
	}
	if match := chineseTime.FindStringSubmatchIndex(text); match != nil {
		period := ""
		if match[2] >= 0 {
			period = text[match[2]:match[3]]
		}
		hour := text[match[4]:match[5]]
		minute := "0"
		if match[6] >= 0 {
			minute = "30"
		} else if match[8] >= 0 {
			minute = text[match[8]:match[9]]
		}
		ampm := ""
		if match[10] >= 0 {
			ampm = text[match[10]:match[11]]
		}
		return chineseHour(hour) + ":" + minute, &[2]int{match[0], match[1]}, period + ampm
	}
	return "", nil, ""
}

func resolveTime(raw, period string) string {
	parts := strings.Split(raw, ":")
	if len(parts) != 2 {
		return ""
	}
	hour, err1 := strconv.Atoi(parts[0])
	minute, err2 := strconv.Atoi(parts[1])
	if err1 != nil || err2 != nil || hour < 0 || hour > 23 || minute < 0 || minute > 59 {
		return ""
	}
	period = strings.ToUpper(strings.TrimSpace(period))
	if (strings.Contains(period, "下午") || strings.Contains(period, "晚上") || strings.Contains(period, "PM")) && hour >= 1 && hour <= 11 {
		hour += 12
	}
	if (strings.Contains(period, "上午") || strings.Contains(period, "早上") || strings.Contains(period, "早晨") || strings.Contains(period, "凌晨") || strings.Contains(period, "AM")) && hour == 12 {
		hour = 0
	}
	if strings.Contains(period, "中午") && hour >= 1 && hour <= 10 {
		hour += 12
	}
	return fmt.Sprintf("%02d:%02d", hour, minute)
}

func chineseHour(value string) string {
	if number, err := strconv.Atoi(value); err == nil {
		return strconv.Itoa(number)
	}
	digits := map[rune]int{'一': 1, '二': 2, '两': 2, '三': 3, '四': 4, '五': 5, '六': 6, '七': 7, '八': 8, '九': 9, '十': 10}
	if value == "十" {
		return "10"
	}
	runes := []rune(value)
	if len(runes) == 2 && runes[1] == '十' {
		return strconv.Itoa(digits[runes[0]] * 10)
	}
	if len(runes) == 3 && runes[1] == '十' {
		return strconv.Itoa(digits[runes[0]]*10 + digits[runes[2]])
	}
	if len(runes) == 1 {
		return strconv.Itoa(digits[runes[0]])
	}
	return "0"
}

func removeRanges(text string, ranges [][2]int) string {
	ordered := append([][2]int(nil), ranges...)
	sort.Slice(ordered, func(i, j int) bool {
		return ordered[i][0] > ordered[j][0]
	})
	for _, span := range ordered {
		if span[0] >= 0 && span[1] <= len(text) && span[0] < span[1] {
			text = text[:span[0]] + text[span[1]:]
		}
	}
	return text
}

func shiftClock(clock string, minutes int) string {
	parsed, err := time.Parse("15:04", clock)
	if err != nil {
		return ""
	}
	total := parsed.Hour()*60 + parsed.Minute() + minutes
	total = ((total % 1440) + 1440) % 1440
	return fmt.Sprintf("%02d:%02d", total/60, total%60)
}

func containsFold(values []string, needle string) bool {
	for _, value := range values {
		if strings.EqualFold(value, needle) {
			return true
		}
	}
	return false
}
