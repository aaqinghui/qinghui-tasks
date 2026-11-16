from __future__ import annotations

import argparse
import getpass
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Any


class CliError(RuntimeError):
    pass


@dataclass
class Config:
    base_url: str
    token: str

    @classmethod
    def load(cls, base_url: str | None = None, token: str | None = None) -> "Config":
        file_config = _read_config_file()
        resolved_url = (
            base_url
            or os.getenv("QINGHUI_API_URL")
            or file_config.get("baseUrl")
            or ""
        ).strip().rstrip("/")
        resolved_token = (
            token
            or os.getenv("QINGHUI_SESSION_TOKEN")
            or file_config.get("token")
            or ""
        ).strip()
        if not resolved_url:
            raise CliError(
                "缺少服务器地址。设置 QINGHUI_API_URL，或传入 --base-url。"
            )
        if not resolved_token:
            raise CliError(
                "缺少登录会话。先运行 qinghui login，或传入 --token。"
            )
        return cls(resolved_url, resolved_token)


class Api:
    def __init__(self, config: Config, device_id: str = "qinghui-cli") -> None:
        self.config = config
        self.device_id = device_id

    def request(
        self,
        method: str,
        path: str,
        payload: dict[str, Any] | None = None,
        query: dict[str, Any] | None = None,
        *,
        idempotency_key: str | None = None,
    ) -> Any:
        url = f"{self.config.base_url}{path}"
        if query:
            clean = {key: value for key, value in query.items() if value is not None}
            if clean:
                url += "?" + urllib.parse.urlencode(clean)
        body = None
        if payload is not None:
            body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        headers = {
            "Authorization": f"Bearer {self.config.token}",
            "Accept": "application/json",
            "User-Agent": "qinghui-cli/0.2.0",
            "X-Device-Id": self.device_id,
        }
        if body is not None:
            headers["Content-Type"] = "application/json"
        if idempotency_key:
            headers["Idempotency-Key"] = idempotency_key
        request = urllib.request.Request(url, data=body, headers=headers, method=method)
        try:
            with urllib.request.urlopen(request, timeout=20) as response:
                raw = response.read()
                return json.loads(raw.decode("utf-8")) if raw else None
        except urllib.error.HTTPError as exc:
            raw = exc.read().decode("utf-8", errors="replace")
            try:
                parsed = json.loads(raw)
                message = parsed.get("error", {}).get("message") or raw
            except json.JSONDecodeError:
                message = raw
            raise CliError(f"HTTP {exc.code}: {message}") from exc
        except urllib.error.URLError as exc:
            raise CliError(f"无法连接服务器：{exc.reason}") from exc
        except TimeoutError as exc:
            raise CliError("请求超时") from exc

    def resolve_task(self, task_id: str) -> dict[str, Any]:
        if len(task_id) >= 16:
            return self.request("GET", f"/v1/tasks/{task_id}")["task"]
        tasks = self.request("GET", "/v1/tasks", query={"limit": 1000})["tasks"]
        matches = [task for task in tasks if task["id"].startswith(task_id)]
        if not matches:
            raise CliError(f"没有找到任务：{task_id}")
        if len(matches) > 1:
            candidates = ", ".join(task["id"][:12] for task in matches[:5])
            raise CliError(f"任务前缀不唯一：{task_id}；候选：{candidates}")
        return matches[0]


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="qinghui", description="清辉清单命令行")
    parser.add_argument("--base-url", help="服务器地址，例如 https://tasks.example.com")
    parser.add_argument("--token", help="登录会话 token；推荐先用 qinghui login 保存")
    parser.add_argument("--device-id", default=os.getenv("QINGHUI_DEVICE_ID", "qinghui-cli"))
    parser.add_argument("--json", action="store_true", dest="json_output")
    subparsers = parser.add_subparsers(dest="command", required=True)

    subparsers.add_parser("whoami", help="查看当前工作区")
    subparsers.add_parser("metadata", help="查看项目、分类和文件夹")

    login_parser = subparsers.add_parser("login", help="登录清辉服务器并保存会话")
    login_parser.add_argument("--email")
    login_parser.add_argument("--password")

    register_parser = subparsers.add_parser("register", help="注册清辉服务器账号")
    register_parser.add_argument("--email")
    register_parser.add_argument("--password")
    register_parser.add_argument("--display-name", default="")

    subparsers.add_parser("logout", help="退出当前清辉服务器会话")

    list_parser = subparsers.add_parser("list", help="列出任务")
    list_parser.add_argument("--from", dest="from_date", help="开始日期 YYYY-MM-DD")
    list_parser.add_argument("--to", dest="to_date", help="结束日期 YYYY-MM-DD")
    list_parser.add_argument("--project")
    list_parser.add_argument("--category")
    list_parser.add_argument("--query", "-q")
    list_parser.add_argument("--completed", action="store_true")
    list_parser.add_argument("--limit", type=int, default=100)

    add_parser = subparsers.add_parser("add", help="新增任务")
    add_parser.add_argument("text", nargs="?", help="自然语言文本，例如“明天下午三点交周报 #工作 !高”")
    add_parser.add_argument("--title")
    add_parser.add_argument("--date", dest="due_date")
    add_parser.add_argument("--time", dest="due_time")
    add_parser.add_argument("--priority", choices=["none", "low", "medium", "high"])
    add_parser.add_argument("--project", default="inbox")
    add_parser.add_argument("--category", default=None, help="分类 ID，例如 work/study/life")
    add_parser.add_argument("--tag", action="append", default=[])
    add_parser.add_argument("--reminder", action="append", default=[])
    add_parser.add_argument("--note", default="")
    add_parser.add_argument("--dry-run", action="store_true")
    add_parser.add_argument("--idempotency-key")

    agent_parser = subparsers.add_parser("agent", help="通过服务端自然语言接口新增任务")
    agent_parser.add_argument("text")
    agent_parser.add_argument("--dry-run", action="store_true")
    agent_parser.add_argument("--idempotency-key")

    done_parser = subparsers.add_parser("done", help="完成任务")
    done_parser.add_argument("task_id")
    done_parser.add_argument("--undo", action="store_true")

    move_parser = subparsers.add_parser("move", help="移动任务到清单")
    move_parser.add_argument("task_id")
    move_parser.add_argument("project")

    delete_parser = subparsers.add_parser("delete", help="软删除任务")
    delete_parser.add_argument("task_id")
    delete_parser.add_argument("--yes", action="store_true", help="确认执行不可撤销的软删除")
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        if args.command == "login":
            base_url = _resolve_auth_base_url(args.base_url)
            email = args.email or input("邮箱：").strip()
            password = args.password or getpass.getpass("密码：")
            response = _auth_request(
                base_url,
                "/v1/auth/login",
                {
                    "email": email,
                    "password": password,
                    "deviceName": "qinghui-cli",
                },
                args.device_id,
            )
            _save_auth_config(base_url, response)
            print(f"已登录：{response['user']['email']}（{response['workspace']['name']}）")
            return 0
        if args.command == "register":
            base_url = _resolve_auth_base_url(args.base_url)
            email = args.email or input("邮箱：").strip()
            password = args.password or getpass.getpass("密码：")
            display_name = args.display_name or input("显示名称：").strip()
            response = _auth_request(
                base_url,
                "/v1/auth/register",
                {
                    "email": email,
                    "password": password,
                    "displayName": display_name,
                    "deviceName": "qinghui-cli",
                },
                args.device_id,
            )
            _save_auth_config(base_url, response)
            print(f"已注册并登录：{response['user']['email']}（{response['workspace']['name']}）")
            return 0
        config = Config.load(args.base_url, args.token)
        api = Api(config, args.device_id)
        if args.command == "logout":
            try:
                api.request("POST", "/v1/auth/logout")
            except CliError as exc:
                if "HTTP 401" not in str(exc):
                    raise
            _clear_auth_token()
            print("已退出当前服务器账号")
            return 0
        result = run_command(api, args)
        if result is not None:
            if args.json_output:
                print(json.dumps(result, ensure_ascii=False, indent=2))
            else:
                render_result(args.command, result)
        return 0
    except CliError as exc:
        print(f"错误：{exc}", file=sys.stderr)
        return 2


def run_command(api: Api, args: argparse.Namespace) -> Any:
    if args.command == "whoami":
        return api.request("GET", "/v1/me")
    if args.command == "metadata":
        return api.request("GET", "/v1/metadata")
    if args.command == "list":
        return api.request(
            "GET",
            "/v1/tasks",
            query={
                "from": args.from_date,
                "to": args.to_date,
                "projectId": args.project,
                "categoryId": args.category,
                "q": args.query,
                "completed": "true" if args.completed else None,
                "limit": args.limit,
            },
        )
    if args.command == "add":
        if args.text and not any(
            [
                args.title,
                args.due_date,
                args.due_time,
                args.priority,
                args.tag,
                args.reminder,
                args.note,
                args.category,
            ]
        ):
            return api.request(
                "POST",
                "/v1/agent/commands",
                {
                    "text": args.text,
                    "timezone": os.getenv("QINGHUI_TIMEZONE", "Asia/Shanghai"),
                    "dryRun": args.dry_run,
                    "idempotencyKey": args.idempotency_key,
                },
            )
        title = (args.title or args.text or "").strip()
        if not title:
            raise CliError("请提供任务标题或自然语言文本")
        payload = {
            "title": title,
            "note": args.note,
            "projectId": args.project,
            "dueDate": args.due_date,
            "dueTime": args.due_time,
            "priority": args.priority or "none",
            "categoryId": args.category,
            "tagNames": args.tag,
            "reminderTimes": args.reminder,
        }
        return api.request(
            "POST",
            "/v1/tasks",
            payload,
            idempotency_key=args.idempotency_key,
        )
    if args.command == "agent":
        return api.request(
            "POST",
            "/v1/agent/commands",
            {
                "text": args.text,
                "timezone": os.getenv("QINGHUI_TIMEZONE", "Asia/Shanghai"),
                "dryRun": args.dry_run,
                "idempotencyKey": args.idempotency_key,
            },
        )
    if args.command == "done":
        task = api.resolve_task(args.task_id)
        return api.request(
            "POST",
            f"/v1/tasks/{task['id']}/complete",
            {"completed": not args.undo, "version": task["version"]},
        )
    if args.command == "move":
        task = api.resolve_task(args.task_id)
        return api.request(
            "POST",
            f"/v1/tasks/{task['id']}/move",
            {"projectId": args.project, "version": task["version"]},
        )
    if args.command == "delete":
        if not args.yes:
            raise CliError("软删除需要显式传入 --yes")
        task = api.resolve_task(args.task_id)
        api.request(
            "DELETE",
            f"/v1/tasks/{task['id']}",
            query={"version": task["version"]},
        )
        return {"deleted": task["id"]}
    raise CliError(f"未知命令：{args.command}")


def render_result(command: str, result: Any) -> None:
    if command in ("whoami", "metadata", "agent"):
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return
    if command == "add":
        if result.get("task"):
            task = result["task"]
            print(result.get("confirmation") or f"已创建：{task['title']} ({task['id']})")
        else:
            print(result.get("confirmation", "已完成解析"))
        return
    if command == "done":
        task = result["task"]
        print(f"{'已完成' if task['completed'] else '已恢复'}：{task['title']}")
        return
    if command == "move":
        task = result["task"]
        print(f"已移动：{task['title']} → {task['projectId']}")
        return
    if command == "delete":
        print(f"已删除：{result['deleted']}")
        return
    if command == "list":
        tasks = result["tasks"]
        if not tasks:
            print("没有任务")
            return
        print(f"{'ID':<10} {'日期':<12} {'时间':<7} {'状态':<5} {'标题'}")
        for task in tasks:
            state = "完成" if task["completed"] else "待办"
            print(
                f"{task['id'][:8]:<10} "
                f"{task.get('dueDate') or '-':<12} "
                f"{task.get('dueTime') or '-':<7} "
                f"{state:<5} "
                f"{task['title']}"
            )
        return
    print(json.dumps(result, ensure_ascii=False, indent=2))


def _read_config_file() -> dict[str, Any]:
    candidates = _config_candidates()
    for path in candidates:
        if path and path.is_file():
            try:
                text = path.read_text(encoding="utf-8").strip()
                return json.loads(text) if text else {}
            except (OSError, json.JSONDecodeError) as exc:
                raise CliError(f"无法读取配置文件 {path}: {exc}") from exc
    return {}


def _config_candidates() -> list[Path | None]:
    return [
        Path(os.getenv("QINGHUI_CONFIG", "")).expanduser()
        if os.getenv("QINGHUI_CONFIG")
        else None,
        Path.home() / ".config" / "qinghui" / "config.json",
        Path.home() / ".qinghui" / "config.json",
    ]


def _writable_config_path() -> Path:
    explicit = os.getenv("QINGHUI_CONFIG", "").strip()
    if explicit:
        return Path(explicit).expanduser()
    for path in _config_candidates():
        if path is not None and path.is_file():
            return path
    return Path.home() / ".config" / "qinghui" / "config.json"


def _write_config_file(config: dict[str, Any]) -> None:
    path = _writable_config_path()
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(config, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    try:
        path.chmod(0o600)
    except OSError:
        pass


def _resolve_auth_base_url(explicit: str | None) -> str:
    file_config = _read_config_file()
    base_url = (
        explicit
        or os.getenv("QINGHUI_API_URL")
        or file_config.get("baseUrl")
        or ""
    ).strip().rstrip("/")
    if not base_url:
        raise CliError("缺少服务器地址。传入 --base-url 或设置 QINGHUI_API_URL。")
    return base_url


def _auth_request(
    base_url: str,
    path: str,
    payload: dict[str, Any],
    device_id: str,
) -> dict[str, Any]:
    request = urllib.request.Request(
        f"{base_url}{path}",
        data=json.dumps(payload, ensure_ascii=False).encode("utf-8"),
        headers={
            "Accept": "application/json",
            "Content-Type": "application/json",
            "User-Agent": "qinghui-cli/0.2.0",
            "X-Device-Id": device_id,
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            return json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        raw = exc.read().decode("utf-8", errors="replace")
        try:
            message = json.loads(raw).get("error", {}).get("message") or raw
        except json.JSONDecodeError:
            message = raw
        raise CliError(f"HTTP {exc.code}: {message}") from exc
    except urllib.error.URLError as exc:
        raise CliError(f"无法连接服务器：{exc.reason}") from exc


def _save_auth_config(base_url: str, response: dict[str, Any]) -> None:
    config = _read_config_file()
    config.update(
        {
            "baseUrl": base_url,
            "token": response["token"],
            "lastEmail": response["user"]["email"],
        }
    )
    _write_config_file(config)


def _clear_auth_token() -> None:
    config = _read_config_file()
    config.pop("token", None)
    _write_config_file(config)


if __name__ == "__main__":
    raise SystemExit(main())
