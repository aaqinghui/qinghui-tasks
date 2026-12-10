#!/usr/bin/env python3
"""Generate lunar calendar data for Android, HarmonyOS and the CLI.

The canonical data lives in design/parity/lunar-calendar.json. Run:

    python3 tools/generate_lunar_calendar.py --write
    python3 tools/generate_lunar_calendar.py --check
"""

from __future__ import annotations

import argparse
import json
import sys
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "design" / "parity" / "lunar-calendar.json"
ANDROID = ROOT / "app/src/main/java/com/qinghui/tasks/data/LunarCalendarData.kt"
HARMONY = ROOT / "harmony/entry/src/main/ets/data/LunarCalendarData.ets"
CLI = ROOT / "tools/qinghui-cli/internal/lunar/data_gen.go"

CATEGORIES = {"statutory", "common", "observance"}


def fail(message: str) -> None:
    raise ValueError(message)


def parse_day(value: str) -> date:
    try:
        return date.fromisoformat(value)
    except ValueError:
        fail(f"invalid date: {value}")


def validate(data: dict) -> None:
    if data.get("version") != 1:
        fail("lunar-calendar.json version must be 1")

    info = data.get("lunarInfo")
    if not isinstance(info, list) or len(info) != 201:
        fail("lunarInfo must contain 201 entries (1900-2100)")
    for value in info:
        if not isinstance(value, str) or not value.startswith("0x") or not 0 <= int(value, 16) <= 0x1FFFF:
            fail(f"invalid lunarInfo value: {value!r}")

    terms = data.get("solarTermNames")
    term_info = data.get("solarTermInfo")
    if not isinstance(terms, list) or len(terms) != 24 or not all(isinstance(t, str) and t for t in terms):
        fail("solarTermNames must contain 24 names")
    if not isinstance(term_info, list) or len(term_info) != 24 or not all(isinstance(t, int) for t in term_info):
        fail("solarTermInfo must contain 24 minute offsets")

    seen = set()
    for festival in data.get("festivals", []):
        fid = festival.get("id")
        if not isinstance(fid, str) or not fid or fid in seen:
            fail(f"festival id must be unique: {fid!r}")
        seen.add(fid)
        if festival.get("category") not in CATEGORIES:
            fail(f"invalid category for {fid}")
        kinds = [
            key
            for key in ("solar", "lunar", "solarTerm", "lunarLastDay", "nthWeekday")
            if key in festival
        ]
        if len(kinds) != 1:
            fail(f"festival {fid} must have exactly one date kind, got {kinds}")
        kind = kinds[0]
        if kind == "solar":
            month, day = festival["solar"]
            if not (1 <= month <= 12 and 1 <= day <= 31):
                fail(f"invalid solar date for {fid}")
        elif kind == "lunar":
            month, day = festival["lunar"]
            if not (1 <= month <= 12 and 1 <= day <= 30):
                fail(f"invalid lunar date for {fid}")
        elif kind == "solarTerm":
            if festival["solarTerm"] not in terms:
                fail(f"unknown solar term for {fid}")
        elif kind == "lunarLastDay":
            if not festival["lunarLastDay"]:
                fail(f"lunarLastDay must be true for {fid}")
        else:
            rule = festival["nthWeekday"]
            if rule.get("month") not in range(1, 13):
                fail(f"invalid nthWeekday month for {fid}")
            if rule.get("week") not in (-1, 1, 2, 3, 4, 5):
                fail(f"invalid nthWeekday week for {fid}")
            if rule.get("weekday") not in range(1, 8):
                fail(f"invalid nthWeekday weekday for {fid}")

    for year, schedule in data.get("annualSchedules", {}).items():
        if not year.isdigit() or not 1900 <= int(year) <= 2100:
            fail(f"invalid schedule year: {year}")
        for entry in schedule.get("off", []):
            start = parse_day(entry["start"])
            end = parse_day(entry["end"])
            if start.year != int(year) or end < start:
                fail(f"invalid off range in {year}: {entry}")
        for value in schedule.get("work", []):
            if parse_day(value).year != int(year):
                fail(f"invalid workday in {year}: {value}")

    for sample in data.get("conversionSamples", []):
        parse_day(sample["solar"])
        if not (1900 <= sample["lunarYear"] <= 2100):
            fail("conversion sample year out of range")
        if sample["lunarMonth"] not in range(1, 13) or sample["lunarDay"] not in range(1, 31):
            fail("conversion sample lunar date out of range")

    for sample in data.get("solarTermSamples", []):
        parse_day(sample["date"])
        if sample["term"] not in terms:
            fail(f"unknown sample term: {sample['term']}")

    for correction in data.get("solarTermCorrections", []):
        if correction.get("year") not in range(1900, 2101):
            fail(f"invalid correction year: {correction.get('year')}")
        if correction.get("termIndex") not in range(0, 24):
            fail(f"invalid correction term index: {correction.get('termIndex')}")
        if parse_day(correction["date"]).year != correction["year"]:
            fail(f"correction date outside its year: {correction}")

    for sample in data.get("recurrenceSamples", []):
        parse_day(sample["base"])
        for value in sample["next"]:
            parse_day(value)


def kotlin_string(value: str) -> str:
    return json.dumps(value, ensure_ascii=False)


def render_kotlin(data: dict) -> str:
    lines = [
        "// Generated by tools/generate_lunar_calendar.py. Edit design/parity/lunar-calendar.json.",
        "package com.qinghui.tasks.data",
        "",
        "import java.time.LocalDate",
        "",
        "internal object LunarCalendarData {",
        "    val lunarInfo: IntArray = intArrayOf(",
    ]
    values = [int(v, 16) for v in data["lunarInfo"]]
    for index in range(0, len(values), 10):
        chunk = ", ".join(f"0x{value:05x}" for value in values[index:index + 10])
        lines.append(f"        {chunk},")
    lines += [
        "    )",
        "",
        "    val solarTermInfo: LongArray = longArrayOf(",
    ]
    term_values = data["solarTermInfo"]
    for index in range(0, len(term_values), 8):
        lines.append("        " + ", ".join(f"{v}L" for v in term_values[index:index + 8]) + ",")
    lines += [
        "    )",
        "",
        "    val solarTermNames: List<String> = listOf(",
    ]
    for name in data["solarTermNames"]:
        lines.append(f"        {kotlin_string(name)},")
    lines += ["    )", "", "    val festivals: List<LunarFestival> = listOf("]
    for festival in data["festivals"]:
        category = {
            "statutory": "LunarFestivalCategory.Statutory",
            "common": "LunarFestivalCategory.Common",
            "observance": "LunarFestivalCategory.Observance",
        }[festival["category"]]
        args = [
            f"id = {kotlin_string(festival['id'])}",
            f"name = {kotlin_string(festival['name'])}",
            f"category = {category}",
        ]
        if "solar" in festival:
            args += [f"solarMonth = {festival['solar'][0]}", f"solarDay = {festival['solar'][1]}"]
        elif "lunar" in festival:
            args += [f"lunarMonth = {festival['lunar'][0]}", f"lunarDay = {festival['lunar'][1]}"]
        elif "solarTerm" in festival:
            args += [f"solarTerm = {kotlin_string(festival['solarTerm'])}"]
        elif "lunarLastDay" in festival:
            args += ["lunarLastDay = true"]
        else:
            rule = festival["nthWeekday"]
            args += [
                f"nthWeekdayMonth = {rule['month']}",
                f"nthWeekdayWeek = {rule['week']}",
                f"nthWeekdayWeekday = {rule['weekday']}",
            ]
        lines.append("        LunarFestival(")
        lines.append("            " + ",\n            ".join(args) + ",")
        lines.append("        ),")
    lines += ["    )", "", "    val annualSchedules: Map<Int, LunarYearSchedule> = mapOf("]
    for year in sorted(data["annualSchedules"], key=int):
        schedule = data["annualSchedules"][year]
        lines.append(f"        {year} to LunarYearSchedule(")
        lines.append("            offRanges = listOf(")
        for entry in schedule["off"]:
            start = parse_day(entry["start"])
            end = parse_day(entry["end"])
            lines.append(
                "                LunarOffRange("
                f"LocalDate.of({start.year}, {start.month}, {start.day}), "
                f"LocalDate.of({end.year}, {end.month}, {end.day})"
                "),"
            )
        lines.append("            ),")
        lines.append("            workdays = setOf(")
        work = [parse_day(value) for value in schedule["work"]]
        for index in range(0, len(work), 4):
            chunk = ", ".join(
                f"LocalDate.of({d.year}, {d.month}, {d.day})" for d in work[index:index + 4]
            )
            lines.append(f"                {chunk},")
        lines.append("            ),")
        lines.append("        ),")
    lines += ["    )", "", "    val solarTermCorrections: Map<Int, LocalDate> = mapOf("]
    for correction in sorted(data.get("solarTermCorrections", []), key=lambda item: (item["year"], item["termIndex"])):
        d = parse_day(correction["date"])
        lines.append(
            f"        {correction['year'] * 100 + correction['termIndex']} to "
            f"LocalDate.of({d.year}, {d.month}, {d.day}),"
        )
    lines += ["    )", "", "    val conversionSamples: List<LunarConversionSample> = listOf("]
    for sample in data["conversionSamples"]:
        d = parse_day(sample["solar"])
        lines.append(
            "        LunarConversionSample("
            f"LocalDate.of({d.year}, {d.month}, {d.day}), "
            f"{sample['lunarYear']}, {sample['lunarMonth']}, {sample['lunarDay']}, "
            f"{str(sample['isLeapMonth']).lower()}"
            "),"
        )
    lines += ["    )", "", "    val solarTermSamples: List<LunarSolarTermSample> = listOf("]
    for sample in data["solarTermSamples"]:
        d = parse_day(sample["date"])
        lines.append(
            "        LunarSolarTermSample("
            f"LocalDate.of({d.year}, {d.month}, {d.day}), {kotlin_string(sample['term'])}"
            "),"
        )
    lines += ["    )", "", "    val recurrenceSamples: List<LunarRecurrenceSample> = listOf("]
    for sample in data["recurrenceSamples"]:
        d = parse_day(sample["base"])
        dates = ", ".join(
            "LocalDate.of({}, {}, {})".format(*parse_day(value).timetuple()[:3])
            for value in sample["next"]
        )
        lines.append(
            "        LunarRecurrenceSample("
            f"LocalDate.of({d.year}, {d.month}, {d.day}), "
            f"{sample['lunarMonth']}, {sample['lunarDay']}, listOf({dates})"
            "),"
        )
    lines += ["    )", "}", ""]
    return "\n".join(lines)


def ark_string(value: str) -> str:
    return "'" + value.replace("\\", "\\\\").replace("'", "\\'") + "'"


def render_harmony(data: dict) -> str:
    lines = [
        "// Generated by tools/generate_lunar_calendar.py. Edit design/parity/lunar-calendar.json.",
        "",
        "export interface LunarFestivalData {",
        "  id: string;",
        "  name: string;",
        "  category: string;",
        "  solarMonth: number;",
        "  solarDay: number;",
        "  lunarMonth: number;",
        "  lunarDay: number;",
        "  solarTerm: string;",
        "  lunarLastDay: boolean;",
        "  nthWeekdayMonth: number;",
        "  nthWeekdayWeek: number;",
        "  nthWeekdayWeekday: number;",
        "}",
        "",
        "export const LUNAR_INFO: number[] = [",
    ]
    values = [int(v, 16) for v in data["lunarInfo"]]
    for index in range(0, len(values), 10):
        lines.append("  " + ", ".join(f"0x{value:05x}" for value in values[index:index + 10]) + ",")
    lines += ["];", "", "export const SOLAR_TERM_INFO: number[] = ["]
    term_values = data["solarTermInfo"]
    for index in range(0, len(term_values), 8):
        lines.append("  " + ", ".join(str(v) for v in term_values[index:index + 8]) + ",")
    lines += ["];", "", "export const SOLAR_TERM_NAMES: string[] = ["]
    for name in data["solarTermNames"]:
        lines.append(f"  {ark_string(name)},")
    lines += ["];", "", "export const LUNAR_FESTIVALS: LunarFestivalData[] = ["]
    for festival in data["festivals"]:
        fields = {
            "id": ark_string(festival["id"]),
            "name": ark_string(festival["name"]),
            "category": ark_string(festival["category"]),
            "solarMonth": "0",
            "solarDay": "0",
            "lunarMonth": "0",
            "lunarDay": "0",
            "solarTerm": "''",
            "lunarLastDay": "false",
            "nthWeekdayMonth": "0",
            "nthWeekdayWeek": "0",
            "nthWeekdayWeekday": "0",
        }
        if "solar" in festival:
            fields["solarMonth"] = str(festival["solar"][0])
            fields["solarDay"] = str(festival["solar"][1])
        elif "lunar" in festival:
            fields["lunarMonth"] = str(festival["lunar"][0])
            fields["lunarDay"] = str(festival["lunar"][1])
        elif "solarTerm" in festival:
            fields["solarTerm"] = ark_string(festival["solarTerm"])
        elif "lunarLastDay" in festival:
            fields["lunarLastDay"] = "true"
        else:
            rule = festival["nthWeekday"]
            fields["nthWeekdayMonth"] = str(rule["month"])
            fields["nthWeekdayWeek"] = str(rule["week"])
            fields["nthWeekdayWeekday"] = str(rule["weekday"])
        body = ", ".join(f"{key}: {value}" for key, value in fields.items())
        lines.append(f"  {{ {body} }},")
    lines += [
        "];",
        "",
        "export interface LunarOffRangeData { start: string; end: string; }",
        "export interface LunarYearScheduleData { year: number; off: LunarOffRangeData[]; work: string[]; }",
        "export const LUNAR_SCHEDULES: LunarYearScheduleData[] = [",
    ]
    for year in sorted(data["annualSchedules"], key=int):
        schedule = data["annualSchedules"][year]
        lines.append(f"  {{ year: {year}, off: [")
        for entry in schedule["off"]:
            lines.append(f"    {{ start: {ark_string(entry['start'])}, end: {ark_string(entry['end'])} }},")
        lines.append("  ], work: [")
        for value in schedule["work"]:
            lines.append(f"    {ark_string(value)},")
        lines.append("  ] },")
    lines += [
        "];",
        "",
        "export interface LunarSolarTermCorrectionData { year: number; termIndex: number; date: string; }",
        "export const LUNAR_SOLAR_TERM_CORRECTIONS: LunarSolarTermCorrectionData[] = [",
    ]
    for correction in sorted(data.get("solarTermCorrections", []), key=lambda item: (item["year"], item["termIndex"])):
        lines.append(
            f"  {{ year: {correction['year']}, termIndex: {correction['termIndex']}, "
            f"date: {ark_string(correction['date'])} }},"
        )
    lines += [
        "];",
        "",
        "export interface LunarConversionSampleData { solar: string; lunarYear: number; lunarMonth: number; lunarDay: number; isLeapMonth: boolean; }",
        "export const LUNAR_CONVERSION_SAMPLES: LunarConversionSampleData[] = [",
    ]
    for sample in data["conversionSamples"]:
        lines.append(
            "  {{ solar: {s}, lunarYear: {y}, lunarMonth: {m}, lunarDay: {d}, isLeapMonth: {l} }},".format(
                s=ark_string(sample["solar"]),
                y=sample["lunarYear"],
                m=sample["lunarMonth"],
                d=sample["lunarDay"],
                l=str(sample["isLeapMonth"]).lower(),
            )
        )
    lines += [
        "];",
        "",
        "export interface LunarSolarTermSampleData { date: string; term: string; }",
        "export const LUNAR_SOLAR_TERM_SAMPLES: LunarSolarTermSampleData[] = [",
    ]
    for sample in data["solarTermSamples"]:
        lines.append(f"  {{ date: {ark_string(sample['date'])}, term: {ark_string(sample['term'])} }},")
    lines += [
        "];",
        "",
        "export interface LunarRecurrenceSampleData { base: string; lunarMonth: number; lunarDay: number; next: string[]; }",
        "export const LUNAR_RECURRENCE_SAMPLES: LunarRecurrenceSampleData[] = [",
    ]
    for sample in data["recurrenceSamples"]:
        dates = ", ".join(ark_string(value) for value in sample["next"])
        lines.append(
            f"  {{ base: {ark_string(sample['base'])}, lunarMonth: {sample['lunarMonth']}, "
            f"lunarDay: {sample['lunarDay']}, next: [{dates}] }},"
        )
    lines += ["];", ""]
    return "\n".join(lines)


def go_string(value: str) -> str:
    return json.dumps(value, ensure_ascii=False)


def render_cli(data: dict) -> str:
    lines = [
        "// Code generated by tools/generate_lunar_calendar.py. DO NOT EDIT.",
        "package lunar",
        "",
        "var lunarInfo = [201]int{",
    ]
    values = [int(v, 16) for v in data["lunarInfo"]]
    for index in range(0, len(values), 10):
        lines.append("\t" + ", ".join(f"0x{value:05x}" for value in values[index:index + 10]) + ",")
    lines += ["}", "", "var solarTermInfo = [24]int64{"]
    term_values = data["solarTermInfo"]
    for index in range(0, len(term_values), 8):
        lines.append("\t" + ", ".join(f"{v}" for v in term_values[index:index + 8]) + ",")
    lines += ["}", "", "var solarTermNames = [24]string{"]
    for name in data["solarTermNames"]:
        lines.append(f"\t{go_string(name)},")
    lines += [
        "}",
        "",
        "type conversionSample struct {",
        "\tSolar      string",
        "\tLunarYear  int",
        "\tLunarMonth int",
        "\tLunarDay   int",
        "\tIsLeap     bool",
        "}",
        "",
        "var conversionSamples = []conversionSample{",
    ]
    for sample in data["conversionSamples"]:
        lines.append(
            "\t{Solar: " + go_string(sample["solar"]) +
            ", LunarYear: " + str(sample["lunarYear"]) +
            ", LunarMonth: " + str(sample["lunarMonth"]) +
            ", LunarDay: " + str(sample["lunarDay"]) +
            ", IsLeap: " + str(sample["isLeapMonth"]).lower() + "},"
        )
    lines += [
        "}",
        "",
        "type recurrenceSample struct {",
        "\tBase       string",
        "\tLunarMonth int",
        "\tLunarDay   int",
        "\tNext       []string",
        "}",
        "",
        "var recurrenceSamples = []recurrenceSample{",
    ]
    for sample in data["recurrenceSamples"]:
        dates = ", ".join(go_string(value) for value in sample["next"])
        lines.append(
            "\t{Base: " + go_string(sample["base"]) +
            ", LunarMonth: " + str(sample["lunarMonth"]) +
            ", LunarDay: " + str(sample["lunarDay"]) +
            ", Next: []string{" + dates + "}},"
        )
    lines += ["}", ""]
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="write generated files")
    parser.add_argument("--check", action="store_true", help="verify generated files are current")
    args = parser.parse_args()
    if not args.write and not args.check:
        parser.error("choose --write or --check")

    data = json.loads(SOURCE.read_text(encoding="utf-8"))
    validate(data)
    outputs = {
        ANDROID: render_kotlin(data),
        HARMONY: render_harmony(data),
        CLI: render_cli(data),
    }
    if args.write:
        for path, content in outputs.items():
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8")
            print(f"wrote {path.relative_to(ROOT)}")
        return 0

    stale = []
    for path, content in outputs.items():
        if not path.exists() or path.read_text(encoding="utf-8") != content:
            stale.append(path.relative_to(ROOT))
    if stale:
        for path in stale:
            print(f"stale: {path}", file=sys.stderr)
        return 1
    print("lunar calendar data is up to date")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
