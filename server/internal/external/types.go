package external

import (
	"context"
	"time"
)

type CalendarSource struct {
	RemoteID    string
	Name        string
	Description string
	Color       string
	ReadOnly    bool
}

type EventRecord struct {
	UID          string
	RecurrenceID string
	ETag         string
	Summary      string
	Description  string
	Location     string
	StartAt      time.Time
	EndAt        time.Time
	AllDay       bool
	Timezone     string
	RRules       []string
	RDates       []string
	ExDates      []string
	Status       string
	URL          string
	SourceName   string
}

type FetchedCalendar struct {
	Source CalendarSource
	Events []EventRecord
}

type Provider interface {
	Fetch(ctx context.Context) ([]FetchedCalendar, error)
}

type Occurrence struct {
	ID             string `json:"id"`
	SubscriptionID string `json:"subscriptionId"`
	CalendarID     string `json:"calendarId"`
	CalendarName   string `json:"calendarName"`
	CalendarColor  string `json:"calendarColor"`
	UID            string `json:"uid"`
	RecurrenceID   string `json:"recurrenceId,omitempty"`
	Title          string `json:"title"`
	Description    string `json:"description"`
	Location       string `json:"location"`
	StartDate      string `json:"startDate"`
	EndDate        string `json:"endDate"`
	StartTime      string `json:"startTime,omitempty"`
	EndTime        string `json:"endTime,omitempty"`
	AllDay         bool   `json:"allDay"`
	Timezone       string `json:"timezone"`
	Status         string `json:"status"`
	URL            string `json:"url,omitempty"`
	SourceName     string `json:"sourceName"`
	Recurring      bool   `json:"recurring"`
}
