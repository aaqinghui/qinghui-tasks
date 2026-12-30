"""Exercise the decision boundary without modifying a checkout or calling a model."""
import copy
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
RUN = HERE / "ai_delivery.py"
CHECK = HERE / "ai_decision.py"


def desktop():
    return {
        "goal": "三端桌面体验，保持任务行为一致",
        "proposal": "改造开源客户端",
        "mode": "open",
        "assumption": "不用外部项目就必须重做整个应用",
        "priorities": ["交付速度", "桌面体验", "长期维护"],
        "options": {
            "改造开源客户端": {
                "approach": "external",
                "evidence": "样例窗口可复用，接口适配待测",
                "tradeoffs": {"交付速度": "窗口已有", "桌面体验": "有三栏", "长期维护": "跨栈同步"},
            },
            "扩展现有工程": {
                "approach": "existing",
                "evidence": "现有任务命令可复用，需核实桌面插件",
                "tradeoffs": {"交付速度": "需做窗口", "桌面体验": "需原型", "长期维护": "共享状态"},
            },
        },
        "recommend": "改造开源客户端",
        "reason": "交付时间优先，先试现成窗口",
        "reconsider_if": "若跨栈边界成本过高就转向复用现有工程",
        "experiment": "比较键盘新建、离线撤销和重开同一记录",
    }


class DecisionTest(unittest.TestCase):
    def invoke(self, data, previous=None, *, integrated=False, args=(), code=0):
        with tempfile.TemporaryDirectory() as tmp:
            cmd = [sys.executable, "-B", str(RUN if integrated else CHECK)]
            if integrated:
                cmd.extend(["--intent", "design"])
            cmd.extend(["--decision", "-", *args])
            if previous is not None:
                path = Path(tmp, "before.json")
                path.write_text(json.dumps(previous), encoding="utf-8")
                cmd.extend(["--previous", str(path)])
            before = set(Path(tmp).iterdir())
            result = subprocess.run(cmd, cwd=tmp, text=True, capture_output=True,
                                    input=json.dumps(data, ensure_ascii=False))
            self.assertEqual(result.returncode, code, result.stdout + result.stderr)
            self.assertEqual(before, set(Path(tmp).iterdir()))
            return result.stdout + result.stderr

    def test_external_rankings_are_not_a_route_comparison(self):
        data = desktop()
        options = data["options"]
        del options["扩展现有工程"]
        for i in range(23):
            options[f"外部项目{i}"] = copy.deepcopy(options["改造开源客户端"])
        self.assertIn("现有", self.invoke(data, integrated=True, code=2))

    def test_retroactive_comparison_can_repair_an_incomplete_old_shortlist(self):
        old = desktop()
        old["options"]["另一个宿主"] = old["options"].pop("扩展现有工程")
        old["options"]["另一个宿主"]["approach"] = "external"
        new = desktop()
        self.invoke(new, old, code=2)
        new["reassessment"] = "旧候选全部是外部宿主，现补充已有工程后仍优先验证窗口。"
        self.assertIn("repaired", self.invoke(new, old))
        self.invoke(old, new, code=2)

    def test_proposal_is_not_a_constraint(self):
        data = desktop()
        data["recommend"] = "扩展现有工程"
        data["reason"] = "保留业务路径，先用窄原型验证窗口"
        self.assertIn("compared", self.invoke(data, integrated=True))

    def test_explicit_choice_keeps_the_boundary(self):
        data = {"mode": "fixed", "goal": "复用批准的宿主", "proposal": "现有壳",
                "constraint": "用户明确要求本期只能用这个壳",
                "recommend": "现有壳", "reason": "只调整导入入口",
                "experiment": "取消导入不写入"}
        self.assertIn("fixed", self.invoke(data))
        data["recommend"] = "替换宿主"
        self.assertIn("指定", self.invoke(data, code=2))
        del data["constraint"]
        self.assertIn("constraint", self.invoke(data, code=2))

    def test_same_criteria_and_real_option_names(self):
        for key, value in (("recommend", "没有比较的方案"), ("proposal", "被漏掉的方案"),
                           ("priorities", ["维护", "维护"]), ("options", []),
                           ("experiment", ""), ("assumption", "   ")):
            with self.subTest(field=key):
                self.invoke(dict(desktop(), **{key: value}), code=2)
        data = desktop()
        del data["options"]["扩展现有工程"]["tradeoffs"]["长期维护"]
        self.assertIn("长期维护", self.invoke(data, code=2))

    def test_changed_priorities_reopen_even_if_recommendation_stays(self):
        old = desktop()
        new = copy.deepcopy(old)
        new["priorities"] = ["长期维护", "桌面体验"]
        for option in new["options"].values():
            del option["tradeoffs"]["交付速度"]
        self.assertIn("重评", self.invoke(new, old, code=2))
        new["reassessment"] = "速度降权，仍选现成窗口，因已证明维护有稳定接口"
        new["options"]["改造开源客户端"]["evidence"] = "对照测试验证接口稳定"
        new["reason"] = "现有窗口更符合体验约束，维护差异已降低"
        self.assertIn("reassessed", self.invoke(new, old))
        new["recommend"] = "扩展现有工程"
        new["reassessment"] = "去掉交付速度后，共用状态和长期维护优先"
        new["reason"] = "相比跨栈边界更少，保留三栏布局"
        self.assertIn("reassessed", self.invoke(new, old))

    def test_a_challenge_alone_cannot_flip_the_decision(self):
        old = desktop()
        self.assertIn("unchanged", self.invoke(old, old))
        new = dict(old, recommend="扩展现有工程", reassessment="用户反问了", reason="改口")
        self.assertIn("依据", self.invoke(new, old, code=2))

    def test_unsubstantiated_release_of_a_constraint(self):
        old = {"mode": "fixed", "goal": "桌面", "proposal": "改造开源客户端",
               "constraint": "必须使用已签约宿主", "reason": "合同范围",
               "recommend": "改造开源客户端", "experiment": "验证合约接口"}
        data = dict(desktop(), reassessment="重新比较")
        self.assertIn("解除", self.invoke(data, old, code=2))

    def test_strategy_checks_before_execution_and_needs_no_checkout(self):
        with tempfile.TemporaryDirectory() as tmp:
            cmd = [sys.executable, "-B", str(RUN), "--intent", "strategy"]
            for flags, code, expected in [
                ([], 0, "NEXT compare"),
                (["--run"], 2, "--decision"),
                (["--resume"], 2, "--decision"),
                (["--previous", "old.json"], 2, "--decision"),
                (["--decision", "-"], 0, "NEXT assess"),
            ]:
                with self.subTest(flags=flags):
                    r = subprocess.run(cmd + flags, cwd=tmp, text=True,
                                       input=json.dumps(desktop()), capture_output=True)
                    self.assertEqual(r.returncode, code, r.stderr)
                    self.assertIn(expected, r.stdout + r.stderr)
            self.assertEqual(list(Path(tmp).iterdir()), [])

    def test_missing_decision_blocks_machine_output_before_git(self):
        with tempfile.TemporaryDirectory() as tmp:
            for flag in ("--summary", "--json"):
                with self.subTest(flag=flag):
                    r = subprocess.run([sys.executable, "-B", str(RUN), "--intent", "strategy", flag],
                                       cwd=tmp, capture_output=True, text=True)
                    self.assertEqual(r.returncode, 2)
                    self.assertIn("--decision", r.stderr)
                    self.assertNotIn("fatal:", r.stderr)
                    result = json.loads(r.stdout)
                    self.assertEqual(result["decision_structure"], "missing")
                    self.assertEqual(result["next"], "compare")
                    self.assertNotIn("passed", result)
            self.assertEqual(list(Path(tmp).iterdir()), [])

    def test_valid_machine_output_outside_git_only_assesses_decision(self):
        for flag in ("--json", "--summary"):
            with self.subTest(flag=flag):
                out = self.invoke(desktop(), args=("--intent", "strategy", flag), integrated=True)
                self.assertEqual(json.loads(out), {
                    "scope": "decision-only", "decision_structure": "compared",
                    "next": "assess", "status": "not-run",
                })

    def test_only_existing_proposal_can_stand_alone(self):
        d = desktop()
        name = "扩展现有工程"
        d.update(proposal=name, recommend=name, options={name: d["options"][name]},
                 reason="现有方案满足全部硬约束，没有必要引入第二个客户端")
        self.assertIn("single-existing", self.invoke(d))
        self.assertIn("unchanged", self.invoke(d, d))
        for key in ("proposal", "recommend"):
            self.invoke(dict(d, **{key: "遗漏的方法"}), code=2)
        d["options"][name]["evidence"] = ""
        self.invoke(d, code=2)
        ext = desktop()
        del ext["options"][name]
        self.assertIn("现有", self.invoke(ext, code=2))

    def test_changing_only_reconsideration_needs_a_reason_not_a_new_winner(self):
        old = desktop()
        new = dict(old, reconsider_if="改成仅在用户要求时重新比较")
        self.assertIn("重评", self.invoke(new, old, code=2))
        new["reassessment"] = "重新核实实验成本，延后第二轮验证"
        self.assertIn("reassessed", self.invoke(new, old))
        new["recommend"] = "扩展现有工程"
        self.assertIn("依据", self.invoke(new, old, code=2))

    def test_previous_explanation_does_not_cover_a_new_threshold(self):
        old = dict(desktop(), reassessment="上次根据成本变化重评")
        new = dict(old, reconsider_if="等桌面失败才考虑")
        self.assertIn("重评", self.invoke(new, old, code=2))
        new["reassessment"] = "现已满足成本上限，改由桌面验收失败触发"
        self.assertIn("reassessed", self.invoke(new, old))

    def test_duplicate_keys_do_not_silently_discard_a_route(self):
        r = subprocess.run([sys.executable, "-B", str(CHECK), "--decision", "-"],
                           text=True, input='{"goal":"one","goal":"two"}', capture_output=True)
        self.assertEqual(r.returncode, 2)
        self.assertIn("重复字段", r.stderr)

    def test_no_permission_or_command_is_taken_from_the_input(self):
        data = dict(desktop(), private="sensitive-text", run="touch unexpected",
                    review=True, through="merge")
        out = self.invoke(data, integrated=True)
        self.assertNotIn("sensitive-text", out)
        self.assertIn("NEXT design", out)
        self.invoke(data, integrated=True, args=["--run"], code=2)


if __name__ == "__main__":
    unittest.main()
