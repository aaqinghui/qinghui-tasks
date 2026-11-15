from __future__ import annotations

from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field


class Model(BaseModel):
    model_config = ConfigDict(extra="ignore", populate_by_name=True)


class ChecklistItemInput(Model):
    id: str | None = None
    title: str = Field(min_length=1, max_length=500)
    completed: bool = False
    sortOrder: int = 0


class TagInput(Model):
    id: str | None = None
    name: str = Field(min_length=1, max_length=120)
    color: str = "#4772FA"


class TaskCreate(Model):
    id: str | None = None
    parentId: str | None = None
    projectId: str = "inbox"
    projectName: str | None = None
    categoryId: str | None = None
    kanbanColumnId: str | None = None
    title: str = Field(min_length=1, max_length=500)
    note: str = ""
    url: str | None = None
    priority: Literal["none", "low", "medium", "high"] = "none"
    pinned: bool = False
    completed: bool = False
    status: Literal["open", "completed", "cancelled"] | None = None
    dueDate: str | None = None
    dueTime: str | None = None
    endDate: str | None = None
    endTime: str | None = None
    timezone: str = "Asia/Shanghai"
    allDay: bool | None = None
    sortOrder: int = 0
    completedAt: str | None = None
    checklistItems: list[ChecklistItemInput] = Field(default_factory=list)
    reminderTimes: list[str] = Field(default_factory=list)
    tagIds: list[str] = Field(default_factory=list)
    tagNames: list[str] = Field(default_factory=list)
    tags: list[TagInput] = Field(default_factory=list)
    repeat: dict[str, Any] | None = None
    source: str = "api"


class TaskPatch(Model):
    parentId: str | None = None
    projectId: str | None = None
    projectName: str | None = None
    categoryId: str | None = None
    kanbanColumnId: str | None = None
    title: str | None = Field(default=None, min_length=1, max_length=500)
    note: str | None = None
    url: str | None = None
    priority: Literal["none", "low", "medium", "high"] | None = None
    pinned: bool | None = None
    completed: bool | None = None
    status: Literal["open", "completed", "cancelled"] | None = None
    dueDate: str | None = None
    dueTime: str | None = None
    endDate: str | None = None
    endTime: str | None = None
    timezone: str | None = None
    allDay: bool | None = None
    sortOrder: int | None = None
    version: int | None = None
    checklistItems: list[ChecklistItemInput] | None = None
    reminderTimes: list[str] | None = None
    tagIds: list[str] | None = None
    tagNames: list[str] | None = None
    tags: list[TagInput] | None = None
    repeat: dict[str, Any] | None = None


class CompleteRequest(Model):
    completed: bool = True
    version: int | None = None


class MoveRequest(Model):
    projectId: str
    version: int | None = None


class SavedFilterInput(Model):
    id: str = Field(min_length=1, max_length=64)
    name: str = Field(min_length=1, max_length=120)
    criteria: dict[str, Any] = Field(default_factory=dict)
    updatedAt: int = 0
    version: int = 1
    deleted: bool = False


class FilterSyncRequest(Model):
    filters: list[SavedFilterInput] = Field(default_factory=list)


class SyncMutation(Model):
    mutationId: str = Field(min_length=8, max_length=128)
    entityType: Literal["task"] = "task"
    entityId: str
    op: Literal["upsert", "delete"]
    baseVersion: int = 0
    entity: dict[str, Any] | None = None


class SyncPushRequest(Model):
    baseRevision: int = 0
    deviceId: str = "unknown"
    mutations: list[SyncMutation]


class SyncPullRequest(Model):
    sinceRevision: int = 0
    deviceId: str = "unknown"
    limit: int = Field(default=200, ge=1, le=1000)


class AgentCommandRequest(Model):
    text: str = Field(min_length=1, max_length=2000)
    timezone: str = "Asia/Shanghai"
    dryRun: bool = False
    idempotencyKey: str | None = Field(default=None, min_length=8, max_length=128)
