// Package lunar converts between civil dates and the Chinese lunar calendar for
// yearly lunar repeats. The supported range is 1900-01-31 through 2100-12-31,
// matching the generated lunarInfo table; unsupported dates return false instead
// of guessing.
package lunar

import "time"

// Date is a lunar calendar date. Year is the lunar year, not the solar year.
type Date struct {
	Year        int
	Month       int
	Day         int
	IsLeapMonth bool
}

const (
	minYear = 1900
	maxYear = 2100
)

var epoch = time.Date(1900, 1, 31, 0, 0, 0, 0, time.UTC)

// SolarToLunar converts a civil date into its lunar date. The supported range is
// 1900-01-31 through 2100-12-31; dates outside it return false.
func SolarToLunar(date time.Time) (Date, bool) {
	day := dateOnly(date)
	offset := int(day.Sub(epoch) / (24 * time.Hour))
	if offset < 0 {
		return Date{}, false
	}
	year := minYear
	for year <= maxYear && offset >= yearDays(year) {
		offset -= yearDays(year)
		year++
	}
	if year > maxYear {
		return Date{}, false
	}
	leap := leapMonth(year)
	for month := 1; month <= 12; month++ {
		length := monthDays(year, month)
		if offset < length {
			return Date{Year: year, Month: month, Day: offset + 1}, true
		}
		offset -= length
		if leap == month {
			leapLength := leapDays(year)
			if offset < leapLength {
				return Date{Year: year, Month: month, Day: offset + 1, IsLeapMonth: true}, true
			}
			offset -= leapLength
		}
	}
	return Date{}, false
}

// LunarToSolar converts a lunar date into its civil date. An invalid leap month or
// an out-of-range day returns false.
func LunarToSolar(lunarYear, lunarMonth, lunarDay int, isLeapMonth bool) (time.Time, bool) {
	if lunarYear < minYear || lunarYear > maxYear ||
		lunarMonth < 1 || lunarMonth > 12 || lunarDay < 1 || lunarDay > 30 {
		return time.Time{}, false
	}
	leap := leapMonth(lunarYear)
	if isLeapMonth && leap != lunarMonth {
		return time.Time{}, false
	}
	offset := 0
	for year := minYear; year < lunarYear; year++ {
		offset += yearDays(year)
	}
	for month := 1; month < lunarMonth; month++ {
		offset += monthDays(lunarYear, month)
		if leap == month {
			offset += leapDays(lunarYear)
		}
	}
	if isLeapMonth {
		offset += monthDays(lunarYear, lunarMonth)
	}
	length := monthDays(lunarYear, lunarMonth)
	if isLeapMonth {
		length = leapDays(lunarYear)
	}
	if lunarDay > length {
		return time.Time{}, false
	}
	offset += lunarDay - 1
	return epoch.AddDate(0, 0, offset), true
}

// NextLunarDate returns the first civil date on or after onOrAfter that matches the
// lunar month and day. For a leap-month anchor, a lunar year that has that leap month
// matches only the leap month; other years fall back to the regular month with the
// same number, so one lunar year never yields two matches.
func NextLunarDate(lunarMonth, lunarDay int, isLeapMonth bool, onOrAfter time.Time) (time.Time, bool) {
	if lunarMonth < 1 || lunarMonth > 12 || lunarDay < 1 || lunarDay > 30 {
		return time.Time{}, false
	}
	target := dateOnly(onOrAfter)
	current, ok := SolarToLunar(target)
	if !ok {
		return time.Time{}, false
	}
	for year := current.Year; year <= maxYear; year++ {
		candidate, exists := lunarDateInYear(year, lunarMonth, lunarDay, isLeapMonth)
		if exists && !candidate.Before(target) {
			return candidate, true
		}
	}
	return time.Time{}, false
}

func lunarDateInYear(year, month, day int, isLeapMonth bool) (time.Time, bool) {
	if !isLeapMonth {
		return LunarToSolar(year, month, day, false)
	}
	if leapMonth(year) == month {
		return LunarToSolar(year, month, day, true)
	}
	return LunarToSolar(year, month, day, false)
}

func dateOnly(value time.Time) time.Time {
	return time.Date(value.Year(), value.Month(), value.Day(), 0, 0, 0, 0, time.UTC)
}

func leapMonth(year int) int {
	if year < minYear || year > maxYear {
		return 0
	}
	return lunarInfo[year-minYear] & 0x0f
}

func monthDays(year, month int) int {
	if year < minYear || year > maxYear || month < 1 || month > 12 {
		return 0
	}
	if lunarInfo[year-minYear]&(0x10000>>uint(month)) != 0 {
		return 30
	}
	return 29
}

func leapDays(year int) int {
	if leapMonth(year) == 0 {
		return 0
	}
	if lunarInfo[year-minYear]&0x10000 != 0 {
		return 30
	}
	return 29
}

func yearDays(year int) int {
	if year < minYear || year > maxYear {
		return 0
	}
	days := 0
	for month := 1; month <= 12; month++ {
		days += monthDays(year, month)
	}
	return days + leapDays(year)
}
