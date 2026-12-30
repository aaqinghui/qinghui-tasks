"""Check the reasoning record, not the truth of the evidence or user consent.

This optional, read-only check can run before a checkout exists. It never
runs supplied commands, chooses a winner or grants permission. Diagnostics
can name missing fields and criteria. Keep decision records non-sensitive.
"""
import argparse
import json
import sys
from pathlib import Path


def require(condition, message):
    if not condition:
        raise ValueError(message)


def filled(value):
    return isinstance(value, str) and bool(value.strip())


def fields(data, *keys):
    require(isinstance(data, dict), "需要 JSON 对象")
    for key in keys:
        require(filled(data.get(key)), f"缺少 {key}")


def validate(data, *, historical=False):
    fields(data, "goal", "proposal", "mode", "recommend", "reason", "experiment")
    if data["mode"] == "fixed":
        fields(data, "constraint")
        require(data["recommend"] == data["proposal"], "不能替换用户明确指定的路线")
        return True
    require(data["mode"] == "open", "mode 仅支持 open 或 fixed")
    fields(data, "assumption", "reconsider_if")
    priorities = data.get("priorities")
    require(isinstance(priorities, list) and priorities and all(map(filled, priorities)),
            "按重要性列出比较标准")
    require(len(set(p.strip().casefold() for p in priorities)) == len(priorities),
            "比较标准不能重复")
    options = data.get("options")
    require(isinstance(options, dict) and all(map(filled, options)),
            "options 应按方案名称列出")
    names = {name.strip().casefold() for name in options}
    require(len(names) == len(options), "路线名称不能重复")
    require(data["proposal"] in options and data["recommend"] in options,
            "用户建议和推荐路线都要进入比较")
    existing = False
    for option in options.values():
        fields(option, "approach", "evidence")
        existing |= option["approach"] == "existing"
        tradeoffs = option.get("tradeoffs")
        fields(tradeoffs, *priorities)
        require(set(tradeoffs) == set(priorities), "对所有路线使用同一组比较标准")
    # Both the proposal and recommendation must name a listed option, so
    # with one entry they must coincide. It still needs evidence and tradeoffs.
    require(existing or historical, "缺少现有工程、现有入口或维持原状的对照")
    return existing


def compare(data, previous=None):
    validate(data)
    if previous is None:
        if data["mode"] == "fixed":
            return "fixed"
        return "single-existing" if len(data["options"]) == 1 else "compared"
    # A real earlier shortlist may have omitted the very alternative now
    # being added. Never fabricate a retrospective comparison for that record.
    if not validate(previous, historical=True):
        require(filled(data.get("reassessment")), "旧记录缺少路线对照，说明本次如何补齐并重评")
        return "repaired"
    if previous["mode"] == "fixed" and (
            data["mode"] != "fixed" or data["proposal"] != previous["proposal"]):
        require(filled(data.get("released_by")), "请核实原约束已解除及其依据")
    # Rewording the recommendation or changing a label isn't new evidence.
    def basis(record):
        options = record.get("options", {}) if record["mode"] == "open" else {}
        return ([record.get(k) for k in ("mode", "goal", "constraint", "assumption",
                                        "priorities", "proposal")],
                {k: (v["approach"], v["evidence"]) for k, v in options.items()})

    changed = basis(data) != basis(previous)
    if data["recommend"] != previous["recommend"]:
        require(changed, "推荐改变但没有新依据。核对事实或补充原判断遗漏的证据")
    # Moving the threshold requires an explanation but provides no evidence
    # for switching winners. Keep it separate from the basis above.
    threshold_changed = data.get("reconsider_if") != previous.get("reconsider_if")
    if changed or threshold_changed or data.get("options") != previous.get("options"):
        note = data.get("reassessment")
        require(filled(note), "依据、标准或改判条件已变，说明重评后维持或改变结论的原因")
        if threshold_changed and filled(previous.get("reassessment")):
            require(note.strip() != previous["reassessment"].strip(), "改判条件已变，需更新重评说明")
        return "reassessed"
    return "unchanged"


def unique_keys(pairs):
    record = dict(pairs)
    require(len(record) == len(pairs), "重复字段可能覆盖一条路线或约束")
    return record


def read_record(path):
    text = sys.stdin.read() if path == "-" else Path(path).read_text(encoding="utf-8")
    return json.loads(text, object_pairs_hook=unique_keys)


def check(decision, previous):
    require(decision != "-" or previous != "-", "两份记录不能共用标准输入")
    return compare(read_record(decision), read_record(previous) if previous else None)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--decision", required=True, help="JSON file or - for stdin")
    parser.add_argument("--previous", help="Earlier decision to compare")
    args = parser.parse_args()
    try:
        print("DECISION", check(args.decision, args.previous), "仅核对结构，未确认事实、授权或实现")
    except (OSError, ValueError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
