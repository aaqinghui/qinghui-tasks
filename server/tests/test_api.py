from __future__ import annotations

import unittest

from fastapi.testclient import TestClient
from sqlalchemy import inspect, text

from app.database import build_engine, ensure_schema
from app.main import create_app


class QinghuiApiTest(unittest.TestCase):
    def setUp(self) -> None:
        self.app = create_app(database_url="sqlite:///:memory:", api_token="secret")
        self.client_context = TestClient(self.app)
        self.client = self.client_context.__enter__()
        self.headers = {
            "Authorization": "Bearer secret",
            "X-Device-Id": "test-device",
        }

    def tearDown(self) -> None:
        self.client_context.__exit__(None, None, None)

    def create_task(self, **overrides) -> dict:
        payload = {
            "title": "交周报",
            "projectId": "inbox",
            "dueDate": "2026-11-14",
            "dueTime": "15:00",
            "reminderTimes": ["14:30"],
            "priority": "high",
            "tagNames": ["工作"],
        }
        payload.update(overrides)
        response = self.client.post("/v1/tasks", headers=self.headers, json=payload)
        self.assertEqual(201, response.status_code, response.text)
        return response.json()["task"]

    def test_health_and_authentication(self) -> None:
        self.assertEqual({"status": "ok"}, self.client.get("/health").json())
        unauthorized = self.client.get("/v1/me")
        self.assertEqual(401, unauthorized.status_code)
        self.assertEqual("UNAUTHORIZED", unauthorized.json()["error"]["code"])
        me = self.client.get("/v1/me", headers=self.headers)
        self.assertEqual(200, me.status_code)
        self.assertEqual("ws_default", me.json()["workspaceId"])

    def test_create_list_and_complete_task(self) -> None:
        task = self.create_task()
        self.assertEqual("交周报", task["title"])
        self.assertEqual("15:00", task["dueTime"])
        self.assertEqual(["14:30"], task["reminderTimes"])
        self.assertEqual(["工作"], task["tagNames"])
        self.assertEqual("high", task["priority"])
        self.assertFalse(task["pinned"])

        listed = self.client.get("/v1/tasks", headers=self.headers)
        self.assertEqual(200, listed.status_code)
        self.assertEqual(1, len(listed.json()["tasks"]))

        completed = self.client.post(
            f"/v1/tasks/{task['id']}/complete",
            headers=self.headers,
            json={"completed": True, "version": task["version"]},
        )
        self.assertEqual(200, completed.status_code, completed.text)
        self.assertTrue(completed.json()["task"]["completed"])
        self.assertEqual("completed", completed.json()["task"]["status"])
        self.assertIsNotNone(completed.json()["task"]["completedAt"])

    def test_pinned_round_trip_and_update(self) -> None:
        task = self.create_task(pinned=True)
        self.assertTrue(task["pinned"])

        updated = self.client.patch(
            f"/v1/tasks/{task['id']}",
            headers=self.headers,
            json={"pinned": False, "version": task["version"]},
        )
        self.assertEqual(200, updated.status_code, updated.text)
        self.assertFalse(updated.json()["task"]["pinned"])

    def test_existing_tasks_table_gets_pinned_column(self) -> None:
        engine = build_engine("sqlite:///:memory:")
        with engine.begin() as connection:
            connection.execute(text("CREATE TABLE tasks (id VARCHAR(64) PRIMARY KEY)"))
        ensure_schema(engine)
        columns = {column["name"] for column in inspect(engine).get_columns("tasks")}
        self.assertIn("pinned", columns)
        self.assertIn("schema_migrations", inspect(engine).get_table_names())

    def test_parent_must_exist_and_cannot_create_a_cycle(self) -> None:
        missing = self.client.post(
            "/v1/tasks",
            headers=self.headers,
            json={"title": "孤儿子任务", "parentId": "missing-parent"},
        )
        self.assertEqual(400, missing.status_code)
        self.assertEqual("INVARIANT", missing.json()["error"]["code"])

        parent = self.create_task(title="父任务")
        child = self.create_task(title="子任务", parentId=parent["id"])
        cycle = self.client.patch(
            f"/v1/tasks/{parent['id']}",
            headers=self.headers,
            json={"parentId": child["id"], "version": parent["version"]},
        )
        self.assertEqual(400, cycle.status_code)
        self.assertEqual("INVARIANT", cycle.json()["error"]["code"])

    def test_stale_version_returns_conflict(self) -> None:
        task = self.create_task()
        missing_version = self.client.patch(
            f"/v1/tasks/{task['id']}",
            headers=self.headers,
            json={"title": "没有版本"},
        )
        self.assertEqual(400, missing_version.status_code)
        self.assertEqual("VALIDATION", missing_version.json()["error"]["code"])
        first = self.client.patch(
            f"/v1/tasks/{task['id']}",
            headers=self.headers,
            json={"title": "更新后的周报", "version": task["version"]},
        )
        self.assertEqual(200, first.status_code, first.text)
        stale = self.client.patch(
            f"/v1/tasks/{task['id']}",
            headers=self.headers,
            json={"title": "过期覆盖", "version": task["version"]},
        )
        self.assertEqual(409, stale.status_code)
        self.assertEqual("CONFLICT", stale.json()["error"]["code"])

    def test_tag_is_reused_within_project(self) -> None:
        first = self.create_task(title="任务一")
        second = self.create_task(title="任务二")
        self.assertEqual(first["tagIds"], second["tagIds"])

    def test_sync_push_is_idempotent(self) -> None:
        task = self.create_task()
        mutation = {
            "mutationId": "mutation-0001",
            "entityType": "task",
            "entityId": task["id"],
            "op": "upsert",
            "baseVersion": task["version"],
            "entity": {**task, "title": "同步更新"},
        }
        first = self.client.post(
            "/v1/sync/push",
            headers=self.headers,
            json={"baseRevision": 1, "deviceId": "test-device", "mutations": [mutation]},
        )
        self.assertEqual(200, first.status_code, first.text)
        self.assertEqual(["mutation-0001"], first.json()["accepted"])
        revision = first.json()["revision"]

        retry = self.client.post(
            "/v1/sync/push",
            headers=self.headers,
            json={"baseRevision": 1, "deviceId": "test-device", "mutations": [mutation]},
        )
        self.assertEqual(200, retry.status_code, retry.text)
        self.assertEqual(["mutation-0001"], retry.json()["duplicates"])
        self.assertEqual(revision, retry.json()["revision"])
        tasks = self.client.get("/v1/tasks", headers=self.headers).json()["tasks"]
        self.assertEqual("同步更新", tasks[0]["title"])

    def test_pull_returns_full_changes(self) -> None:
        task = self.create_task()
        pulled = self.client.post(
            "/v1/sync/pull",
            headers=self.headers,
            json={"sinceRevision": 0, "deviceId": "test-device"},
        )
        self.assertEqual(200, pulled.status_code, pulled.text)
        body = pulled.json()
        self.assertEqual(1, body["revision"])
        self.assertEqual(1, len(body["changes"]))
        self.assertEqual(task["id"], body["changes"][0]["entityId"])
        empty = self.client.post(
            "/v1/sync/pull",
            headers=self.headers,
            json={"sinceRevision": body["revision"], "deviceId": "test-device"},
        )
        self.assertEqual([], empty.json()["changes"])

    def test_saved_filters_sync_through_metadata(self) -> None:
        first = self.client.post(
            "/v1/filters/sync",
            headers=self.headers,
            json={
                "filters": [
                    {
                        "id": "filter_demo",
                        "name": "工作高优先级",
                        "criteria": {"categoryId": "work", "priority": "high"},
                        "updatedAt": 1_700_000_000_000,
                        "version": 1,
                        "deleted": False,
                    }
                ]
            },
        )
        self.assertEqual(200, first.status_code, first.text)
        metadata = self.client.get("/v1/metadata", headers=self.headers).json()
        self.assertEqual("工作高优先级", metadata["filters"][0]["name"])

        deleted = self.client.post(
            "/v1/filters/sync",
            headers=self.headers,
            json={
                "filters": [
                    {
                        "id": "filter_demo",
                        "name": "工作高优先级",
                        "criteria": {"categoryId": "work", "priority": "high"},
                        "updatedAt": 1_700_000_001_000,
                        "version": 2,
                        "deleted": True,
                    }
                ]
            },
        )
        self.assertEqual(200, deleted.status_code, deleted.text)
        self.assertEqual([], self.client.get("/v1/metadata", headers=self.headers).json()["filters"])

    def test_agent_quick_add(self) -> None:
        response = self.client.post(
            "/v1/agent/commands",
            headers=self.headers,
            json={
                "text": "明天下午3点开会 #工作 !高 提前30分钟",
                "timezone": "Asia/Shanghai",
            },
        )
        self.assertEqual(200, response.status_code, response.text)
        body = response.json()
        self.assertEqual("create_task", body["command"])
        self.assertEqual("开会", body["task"]["title"])
        self.assertEqual("15:00", body["task"]["dueTime"])
        self.assertEqual(["14:30"], body["task"]["reminderTimes"])
        self.assertEqual("high", body["task"]["priority"])
        self.assertEqual(["工作"], body["task"]["tagNames"])

    def test_metadata_contains_seeded_defaults(self) -> None:
        response = self.client.get("/v1/metadata", headers=self.headers)
        self.assertEqual(200, response.status_code, response.text)
        body = response.json()
        self.assertEqual(["inbox"], [project["id"] for project in body["projects"]])
        self.assertEqual({"work", "study", "life"}, {item["id"] for item in body["categories"]})

    def test_create_task_idempotency_key(self) -> None:
        headers = {**self.headers, "Idempotency-Key": "create-0001"}
        payload = {"title": "只创建一次", "dueDate": "2026-11-16"}
        first = self.client.post("/v1/tasks", headers=headers, json=payload)
        second = self.client.post("/v1/tasks", headers=headers, json=payload)
        self.assertEqual(201, first.status_code, first.text)
        self.assertEqual(201, second.status_code, second.text)
        self.assertEqual(first.json()["task"]["id"], second.json()["task"]["id"])
        tasks = self.client.get("/v1/tasks", headers=self.headers).json()["tasks"]
        self.assertEqual(1, len(tasks))

    def test_agent_idempotency_key(self) -> None:
        payload = {
            "text": "明天下午3点开会",
            "timezone": "Asia/Shanghai",
            "idempotencyKey": "agent-0001",
        }
        first = self.client.post("/v1/agent/commands", headers=self.headers, json=payload)
        second = self.client.post("/v1/agent/commands", headers=self.headers, json=payload)
        self.assertEqual(200, first.status_code, first.text)
        self.assertEqual(200, second.status_code, second.text)
        self.assertEqual(first.json()["task"]["id"], second.json()["task"]["id"])
        tasks = self.client.get("/v1/tasks", headers=self.headers).json()["tasks"]
        self.assertEqual(1, len(tasks))

    def test_client_tag_id_is_preserved(self) -> None:
        task = self.create_task(
            tagNames=[],
            tags=[{"id": "tag_local_1", "name": "公司", "color": "#4772FA"}],
        )
        self.assertEqual(["tag_local_1"], task["tagIds"])
        metadata = self.client.get("/v1/metadata", headers=self.headers).json()
        tags = metadata["projects"][0]["tags"]
        self.assertIn(
            {"id": "tag_local_1", "name": "公司", "color": "#4772FA"},
            tags,
        )


if __name__ == "__main__":
    unittest.main()
