from __future__ import annotations

import uuid
from datetime import date, datetime, time, timezone
from typing import Any, Iterable

from fastapi import HTTPException, status
from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from .models import (
    Category,
    ChecklistItem,
    KanbanColumn,
    MutationReceipt,
    Project,
    ProjectFolder,
    Reminder,
    SavedFilter,
    SyncChange,
    Tag,
    Task,
    Workspace,
)
from .schemas import TaskCreate, TaskPatch


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


def iso(value: datetime | None) -> str | None:
    if value is None:
        return None
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc).isoformat().replace("+00:00", "Z")


def parse_date(value: str | None) -> date | None:
    if value in (None, ""):
        return None
    try:
        return date.fromisoformat(value)
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={"code": "VALIDATION", "message": f"Invalid date: {value}"},
        ) from exc


def parse_time(value: str | None) -> time | None:
    if value in (None, ""):
        return None
    try:
        return time.fromisoformat(value)
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={"code": "VALIDATION", "message": f"Invalid time: {value}"},
        ) from exc


def parse_datetime(value: str | None) -> datetime | None:
    if value in (None, ""):
        return None
    normalized = value.replace("Z", "+00:00")
    try:
        parsed = datetime.fromisoformat(normalized)
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={"code": "VALIDATION", "message": f"Invalid datetime: {value}"},
        ) from exc
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc)


def new_id(prefix: str) -> str:
    return f"{prefix}_{uuid.uuid4().hex}"


def fail(code: str, message: str, http_status: int = status.HTTP_400_BAD_REQUEST) -> None:
    raise HTTPException(status_code=http_status, detail={"code": code, "message": message})


def ensure_workspace(session: Session, workspace_id: str) -> Workspace:
    workspace = session.get(Workspace, workspace_id)
    if workspace is None:
        fail("NOT_FOUND", "Workspace not found", status.HTTP_404_NOT_FOUND)
    return workspace


def seed_defaults(session: Session, workspace_id: str) -> Workspace:
    workspace = session.get(Workspace, workspace_id)
    if workspace is not None:
        return workspace

    now = utcnow()
    workspace = Workspace(
        id=workspace_id,
        name="清辉清单",
        revision=0,
        created_at=now,
        updated_at=now,
    )
    session.add(workspace)
    session.add_all(
        [
            Project(
                id="inbox",
                workspace_id=workspace_id,
                folder_id=None,
                name="收集箱",
                color="#4772FA",
                icon="",
                sort_order=-1_000_000,
                archived=False,
                version=1,
                created_at=now,
                updated_at=now,
            ),
            Category(
                id="work",
                workspace_id=workspace_id,
                name="工作",
                color="#E74C3C",
                icon="🎯",
                sort_order=10,
                version=1,
                created_at=now,
                updated_at=now,
            ),
            Category(
                id="study",
                workspace_id=workspace_id,
                name="学习",
                color="#3498DB",
                icon="📖",
                sort_order=20,
                version=1,
                created_at=now,
                updated_at=now,
            ),
            Category(
                id="life",
                workspace_id=workspace_id,
                name="生活",
                color="#27AE60",
                icon="☘️",
                sort_order=30,
                version=1,
                created_at=now,
                updated_at=now,
            ),
        ]
    )
    default_columns = [
        ("doing", "进行中", "#E74C3C", "⏳", True, 0),
        ("short_term", "短期", "#3498DB", "📋", False, 10),
        ("long_term", "长期", "#9B59B6", "🤔", False, 20),
        ("completed", "已完成", "#27AE60", "✅", True, 100),
        ("abandoned", "放弃", "#7F8C8D", "🚫", True, 110),
    ]
    for column_id, name, color, icon, fixed, sort_order in default_columns:
        session.add(
            KanbanColumn(
                id=f"inbox__{column_id}",
                workspace_id=workspace_id,
                project_id="inbox",
                name=name,
                color=color,
                icon=icon,
                is_fixed=fixed,
                sort_order=sort_order,
                version=1,
                created_at=now,
                updated_at=now,
            )
        )
    session.commit()
    return workspace


def resolve_project(
    session: Session,
    workspace_id: str,
    project_id: str | None,
    project_name: str | None,
    now: datetime,
) -> str:
    normalized = (project_id or "inbox").strip() or "inbox"
    project = session.scalar(
        select(Project).where(
            Project.workspace_id == workspace_id,
            Project.id == normalized,
            Project.deleted_at.is_(None),
        )
    )
    if project is None:
        project = Project(
            id=normalized,
            workspace_id=workspace_id,
            folder_id=None,
            name=(project_name or normalized).strip() or normalized,
            color="#4772FA",
            icon="",
            sort_order=0,
            archived=False,
            version=1,
            created_at=now,
            updated_at=now,
        )
        session.add(project)
        session.flush()
    if project.archived:
        fail("INVARIANT", "Cannot add tasks to an archived project")
    return normalized


def resolve_tags(
    session: Session,
    workspace_id: str,
    project_id: str,
    tag_ids: Iterable[str] | None,
    tag_names: Iterable[str] | None,
    tag_specs: Iterable[Any] | None,
    now: datetime,
) -> list[Tag]:
    result: dict[str, Tag] = {}
    ids = {value.strip() for value in (tag_ids or []) if value and value.strip()}
    if ids:
        for tag in session.scalars(
            select(Tag).where(
                Tag.workspace_id == workspace_id,
                Tag.id.in_(ids),
                Tag.deleted_at.is_(None),
            )
        ):
            result[tag.id] = tag

    for raw_name in tag_names or []:
        name = raw_name.strip().lstrip("#")
        if not name:
            continue
        existing = session.scalar(
            select(Tag).where(
                Tag.workspace_id == workspace_id,
                Tag.project_id == project_id,
                func.lower(Tag.name) == name.lower(),
                Tag.deleted_at.is_(None),
            )
        )
        if existing is None:
            existing = Tag(
                id=new_id("tag"),
                workspace_id=workspace_id,
                project_id=project_id,
                name=name,
                color="#4772FA",
                version=1,
                created_at=now,
                updated_at=now,
            )
            session.add(existing)
            session.flush()
        result[existing.id] = existing

    for spec in tag_specs or []:
        name = spec.name.strip().lstrip("#")
        if not name:
            continue
        existing = None
        if spec.id:
            existing = session.scalar(
                select(Tag).where(
                    Tag.workspace_id == workspace_id,
                    Tag.id == spec.id,
                )
            )
        if existing is None:
            existing = session.scalar(
                select(Tag).where(
                    Tag.workspace_id == workspace_id,
                    Tag.project_id == project_id,
                    func.lower(Tag.name) == name.lower(),
                    Tag.deleted_at.is_(None),
                )
            )
        if existing is None:
            existing = Tag(
                id=spec.id or new_id("tag"),
                workspace_id=workspace_id,
                project_id=project_id,
                name=name,
                color=spec.color,
                version=1,
                created_at=now,
                updated_at=now,
            )
            session.add(existing)
            session.flush()
        result[existing.id] = existing
    return sorted(result.values(), key=lambda tag: tag.name.lower())


def validate_parent(
    session: Session,
    workspace_id: str,
    task_id: str,
    parent_id: str | None,
) -> str | None:
    if not parent_id:
        return None
    if parent_id == task_id:
        fail("INVARIANT", "A task cannot be its own parent")
    current_id = parent_id
    visited: set[str] = set()
    while current_id:
        if current_id in visited or current_id == task_id:
            fail("INVARIANT", "Task parent relationship contains a cycle")
        visited.add(current_id)
        parent = session.scalar(
            select(Task).where(
                Task.workspace_id == workspace_id,
                Task.id == current_id,
                Task.deleted_at.is_(None),
            )
        )
        if parent is None:
            fail("INVARIANT", "Parent task not found")
        current_id = parent.parent_id
    return parent_id


def replace_checklist(session: Session, task: Task, items: list[Any], now: datetime) -> None:
    for item in list(task.checklist_items):
        session.delete(item)
    task.checklist_items.clear()
    for index, item in enumerate(items):
        title = item.title.strip()
        if not title:
            continue
        checklist = ChecklistItem(
            id=item.id or new_id("check"),
            task_id=task.id,
            title=title,
            completed=item.completed,
            sort_order=item.sortOrder if item.sortOrder else index,
            created_at=now,
            updated_at=now,
        )
        task.checklist_items.append(checklist)


def replace_reminders(session: Session, task: Task, values: list[str], timezone_name: str, now: datetime) -> None:
    for reminder in list(task.reminders):
        session.delete(reminder)
    task.reminders.clear()
    seen: set[str] = set()
    for index, raw in enumerate(values):
        normalized = raw.strip()
        if not normalized or normalized in seen:
            continue
        parsed = parse_time(normalized)
        if parsed is None:
            continue
        seen.add(normalized)
        task.reminders.append(
            Reminder(
                id=new_id("reminder"),
                task_id=task.id,
                occurrence_date=None,
                trigger_time=parsed,
                timezone=timezone_name,
                note="",
                sort_order=index,
                delivered_at=None,
                created_at=now,
                updated_at=now,
            )
        )


def task_to_dict(task: Task) -> dict[str, Any]:
    return {
        "id": task.id,
        "workspaceId": task.workspace_id,
        "parentId": task.parent_id,
        "projectId": task.project_id,
        "categoryId": task.category_id,
        "kanbanColumnId": task.kanban_column_id,
        "title": task.title,
        "note": task.note,
        "url": task.url,
        "priority": task.priority,
        "pinned": task.pinned,
        "status": task.status,
        "completed": task.status == "completed",
        "dueDate": task.due_date.isoformat() if task.due_date else None,
        "dueTime": task.due_time.strftime("%H:%M") if task.due_time else None,
        "endDate": task.end_date.isoformat() if task.end_date else None,
        "endTime": task.end_time.strftime("%H:%M") if task.end_time else None,
        "timezone": task.timezone,
        "allDay": task.all_day,
        "sortOrder": task.sort_order,
        "completedAt": iso(task.completed_at),
        "createdAt": iso(task.created_at),
        "updatedAt": iso(task.updated_at),
        "deletedAt": iso(task.deleted_at),
        "version": task.version,
        "updatedBy": task.updated_by,
        "repeat": task.repeat_json,
        "checklistItems": [
            {
                "id": item.id,
                "title": item.title,
                "completed": item.completed,
                "sortOrder": item.sort_order,
            }
            for item in task.checklist_items
        ],
        "reminderTimes": [
            reminder.trigger_time.strftime("%H:%M")
            for reminder in task.reminders
        ],
        "tagIds": [tag.id for tag in task.tags],
        "tagNames": [tag.name for tag in task.tags],
    }


def record_change(
    session: Session,
    workspace: Workspace,
    task: Task,
    operation: str,
    actor_id: str,
    device_id: str,
) -> None:
    workspace.revision += 1
    workspace.updated_at = utcnow()
    snapshot = task_to_dict(task)
    session.add(
        SyncChange(
            revision=workspace.revision,
            workspace_id=workspace.id,
            entity_type="task",
            entity_id=task.id,
            operation=operation,
            payload_json=snapshot,
            entity_version=task.version,
            actor_id=actor_id,
            device_id=device_id,
            created_at=workspace.updated_at,
        )
    )


def create_task(
    session: Session,
    workspace: Workspace,
    payload: TaskCreate,
    actor_id: str,
    device_id: str,
) -> Task:
    now = utcnow()
    task_id = payload.id or new_id("task")
    if session.get(Task, task_id) is not None:
        fail("CONFLICT", f"Task already exists: {task_id}", status.HTTP_409_CONFLICT)
    title = payload.title.strip()
    if not title:
        fail("VALIDATION", "Task title must not be blank")
    project_id = resolve_project(
        session,
        workspace.id,
        payload.projectId,
        payload.projectName,
        now,
    )
    task_status = payload.status or ("completed" if payload.completed else "open")
    if task_status == "completed":
        completed_at = parse_datetime(payload.completedAt) or now
    else:
        completed_at = None
    due_time = parse_time(payload.dueTime)
    all_day = payload.allDay if payload.allDay is not None else due_time is None
    task = Task(
        id=task_id,
        workspace_id=workspace.id,
        parent_id=validate_parent(session, workspace.id, task_id, payload.parentId),
        project_id=project_id,
        category_id=payload.categoryId,
        kanban_column_id=payload.kanbanColumnId,
        title=title,
        note=payload.note,
        url=payload.url or None,
        priority=payload.priority,
        pinned=payload.pinned,
        status=task_status,
        due_date=parse_date(payload.dueDate),
        due_time=due_time,
        end_date=parse_date(payload.endDate),
        end_time=parse_time(payload.endTime),
        timezone=payload.timezone,
        all_day=all_day,
        sort_order=payload.sortOrder,
        repeat_json=payload.repeat,
        completed_at=completed_at,
        created_at=now,
        updated_at=now,
        deleted_at=None,
        version=1,
        updated_by=actor_id,
    )
    if task.end_date and task.due_date and task.end_date < task.due_date:
        fail("VALIDATION", "endDate must not be before dueDate")
    session.add(task)
    session.flush()
    replace_checklist(session, task, payload.checklistItems, now)
    replace_reminders(session, task, payload.reminderTimes, task.timezone, now)
    task.tags = resolve_tags(
        session,
        workspace.id,
        task.project_id,
        payload.tagIds,
        payload.tagNames,
        payload.tags,
        now,
    )
    session.flush()
    record_change(session, workspace, task, "upsert", actor_id, device_id)
    session.flush()
    return task


def update_task(
    session: Session,
    workspace: Workspace,
    task: Task,
    payload: TaskPatch,
    actor_id: str,
    device_id: str,
) -> Task:
    patch = payload.model_dump(exclude_unset=True)
    version = patch.pop("version", None)
    if version is None:
        fail("VALIDATION", "version is required for task updates")
    if version != task.version:
        fail("CONFLICT", "Task version is stale", status.HTTP_409_CONFLICT)
    now = utcnow()
    if "title" in patch:
        title = (payload.title or "").strip()
        if not title:
            fail("VALIDATION", "Task title must not be blank")
        task.title = title
    if "note" in patch:
        task.note = payload.note or ""
    if "url" in patch:
        task.url = payload.url or None
    if "parentId" in patch:
        task.parent_id = validate_parent(session, workspace.id, task.id, payload.parentId)
    if "projectId" in patch:
        previous_project_id = task.project_id
        task.project_id = resolve_project(
            session,
            workspace.id,
            payload.projectId,
            payload.projectName,
            now,
        )
        if task.project_id != previous_project_id and "kanbanColumnId" not in patch:
            task.kanban_column_id = None
    if "categoryId" in patch:
        task.category_id = payload.categoryId or None
    if "kanbanColumnId" in patch:
        task.kanban_column_id = payload.kanbanColumnId or None
    if "priority" in patch:
        task.priority = payload.priority or "none"
    if "pinned" in patch and payload.pinned is not None:
        task.pinned = payload.pinned
    if "dueDate" in patch:
        task.due_date = parse_date(payload.dueDate)
    if "dueTime" in patch:
        task.due_time = parse_time(payload.dueTime)
    if "endDate" in patch:
        task.end_date = parse_date(payload.endDate)
    if "endTime" in patch:
        task.end_time = parse_time(payload.endTime)
    if "timezone" in patch and payload.timezone:
        task.timezone = payload.timezone
    if "sortOrder" in patch and payload.sortOrder is not None:
        task.sort_order = payload.sortOrder
    if "repeat" in patch:
        task.repeat_json = payload.repeat
    if "allDay" in patch and payload.allDay is not None:
        task.all_day = payload.allDay
    elif "dueTime" in patch:
        task.all_day = task.due_time is None

    if "status" in patch or "completed" in patch:
        requested_status = payload.status
        if requested_status is None and payload.completed is not None:
            requested_status = "completed" if payload.completed else "open"
        task.status = requested_status or task.status
        if task.status == "completed":
            task.completed_at = task.completed_at or now
        else:
            task.completed_at = None

    if task.end_date and task.due_date and task.end_date < task.due_date:
        fail("VALIDATION", "endDate must not be before dueDate")
    if "checklistItems" in patch:
        replace_checklist(session, task, payload.checklistItems or [], now)
    if "reminderTimes" in patch:
        replace_reminders(session, task, payload.reminderTimes or [], task.timezone, now)
    if "tagIds" in patch or "tagNames" in patch or "tags" in patch:
        if "tagIds" in patch and "tagNames" not in patch and "tags" not in patch:
            task.tags = resolve_tags(session, workspace.id, task.project_id, payload.tagIds, [], [], now)
        elif "tagIds" not in patch and ("tagNames" in patch or "tags" in patch):
            existing = [tag.id for tag in task.tags]
            task.tags = resolve_tags(
                session,
                workspace.id,
                task.project_id,
                existing,
                payload.tagNames,
                payload.tags,
                now,
            )
        else:
            task.tags = resolve_tags(
                session,
                workspace.id,
                task.project_id,
                payload.tagIds,
                payload.tagNames,
                payload.tags,
                now,
            )
    task.version += 1
    task.updated_at = now
    task.updated_by = actor_id
    task.deleted_at = None
    session.flush()
    record_change(session, workspace, task, "upsert", actor_id, device_id)
    session.flush()
    return task


def soft_delete_task(
    session: Session,
    workspace: Workspace,
    task: Task,
    actor_id: str,
    device_id: str,
    expected_version: int | None = None,
) -> Task:
    if expected_version is not None and expected_version != task.version:
        fail("CONFLICT", "Task version is stale", status.HTTP_409_CONFLICT)
    now = utcnow()
    task.deleted_at = now
    task.updated_at = now
    task.updated_by = actor_id
    task.version += 1
    session.flush()
    record_change(session, workspace, task, "delete", actor_id, device_id)
    session.flush()
    return task


def find_task(session: Session, workspace_id: str, task_id: str, include_deleted: bool = False) -> Task:
    stmt = select(Task).where(Task.workspace_id == workspace_id, Task.id == task_id)
    if not include_deleted:
        stmt = stmt.where(Task.deleted_at.is_(None))
    task = session.scalar(stmt)
    if task is None:
        fail("NOT_FOUND", "Task not found", status.HTTP_404_NOT_FOUND)
    return task


def list_tasks(
    session: Session,
    workspace_id: str,
    *,
    project_id: str | None = None,
    category_id: str | None = None,
    date_from: str | None = None,
    date_to: str | None = None,
    completed: bool | None = None,
    query: str | None = None,
    limit: int = 200,
) -> list[Task]:
    stmt = select(Task).where(Task.workspace_id == workspace_id, Task.deleted_at.is_(None))
    if project_id:
        stmt = stmt.where(Task.project_id == project_id)
    if category_id:
        stmt = stmt.where(Task.category_id == category_id)
    if completed is True:
        stmt = stmt.where(Task.status == "completed")
    elif completed is False:
        stmt = stmt.where(Task.status != "completed")
    if date_from or date_to:
        from_date = parse_date(date_from) if date_from else None
        to_date = parse_date(date_to) if date_to else None
        conditions = []
        if from_date and to_date:
            conditions.extend(
                [
                    Task.due_date.between(from_date, to_date),
                    Task.end_date.between(from_date, to_date),
                    (Task.due_date <= from_date) & (Task.end_date >= to_date),
                ]
            )
        elif from_date:
            conditions.extend(
                [
                    Task.due_date >= from_date,
                    Task.end_date >= from_date,
                ]
            )
        elif to_date:
            conditions.extend(
                [
                    Task.due_date <= to_date,
                    Task.end_date <= to_date,
                ]
            )
        stmt = stmt.where(or_(*conditions))
    if query and query.strip():
        needle = f"%{query.strip()}%"
        stmt = stmt.where(or_(Task.title.ilike(needle), Task.note.ilike(needle)))
    stmt = stmt.order_by(
        Task.due_date.is_(None),
        Task.due_date,
        Task.due_time.is_(None),
        Task.due_time,
        Task.created_at.desc(),
    ).limit(limit)
    return list(session.scalars(stmt).unique())


def metadata_to_dict(session: Session, workspace: Workspace) -> dict[str, Any]:
    def serialize_project(project: Project) -> dict[str, Any]:
        return {
            "id": project.id,
            "name": project.name,
            "color": project.color,
            "icon": project.icon,
            "sort": project.sort_order,
            "folderId": project.folder_id or "",
            "archived": project.archived,
            "modifiedAt": int(project.updated_at.timestamp() * 1000),
            "version": project.version,
        }

    projects = list(
        session.scalars(
            select(Project)
            .where(Project.workspace_id == workspace.id, Project.deleted_at.is_(None))
            .order_by(Project.sort_order, Project.name)
        )
    )
    tags = list(
        session.scalars(
            select(Tag)
            .where(Tag.workspace_id == workspace.id, Tag.deleted_at.is_(None))
            .order_by(Tag.project_id, Tag.name)
        )
    )
    tags_by_project: dict[str, list[dict[str, Any]]] = {}
    for tag in tags:
        tags_by_project.setdefault(tag.project_id, []).append(
            {"id": tag.id, "name": tag.name, "color": tag.color}
        )
    project_items = []
    for project in projects:
        item = serialize_project(project)
        item["tags"] = tags_by_project.get(project.id, [])
        project_items.append(item)
    categories = [
        {
            "id": category.id,
            "name": category.name,
            "color": category.color,
            "icon": category.icon,
            "updatedAt": int(category.updated_at.timestamp() * 1000),
            "version": category.version,
        }
        for category in session.scalars(
            select(Category)
            .where(Category.workspace_id == workspace.id, Category.deleted_at.is_(None))
            .order_by(Category.sort_order, Category.name)
        )
    ]
    folders = [
        {
            "id": folder.id,
            "name": folder.name,
            "icon": folder.icon,
            "parentId": folder.parent_id or "",
            "sort": folder.sort_order,
            "collapsed": folder.collapsed,
            "version": folder.version,
        }
        for folder in session.scalars(
            select(ProjectFolder)
            .where(ProjectFolder.workspace_id == workspace.id, ProjectFolder.deleted_at.is_(None))
            .order_by(ProjectFolder.sort_order, ProjectFolder.name)
        )
    ]
    statuses = [
        {
            "id": column.id.split("__")[-1],
            "projectId": column.project_id,
            "name": column.name,
            "color": column.color,
            "icon": column.icon,
            "isFixed": column.is_fixed,
            "sort": column.sort_order,
        }
        for column in session.scalars(
            select(KanbanColumn)
            .where(KanbanColumn.workspace_id == workspace.id, KanbanColumn.deleted_at.is_(None))
            .order_by(KanbanColumn.sort_order, KanbanColumn.name)
        )
    ]
    filters = [
        {
            "id": item.id,
            "name": item.name,
            "criteria": item.criteria_json,
            "updatedAt": int(item.updated_at.timestamp() * 1000),
            "version": item.version,
            "deleted": False,
        }
        for item in session.scalars(
            select(SavedFilter)
            .where(SavedFilter.workspace_id == workspace.id, SavedFilter.deleted_at.is_(None))
            .order_by(SavedFilter.name, SavedFilter.id)
        )
    ]
    return {
        "revision": workspace.revision,
        "projects": project_items,
        "categories": categories,
        "folders": folders,
        "kanbanStatuses": statuses,
        "filters": filters,
    }


def apply_sync_mutation(
    session: Session,
    workspace: Workspace,
    mutation: Any,
    actor_id: str,
    device_id: str,
) -> tuple[dict[str, Any], int, bool]:
    receipt = session.get(MutationReceipt, mutation.mutationId)
    if receipt is not None:
        task = session.get(Task, mutation.entityId)
        if task is None:
            fail("NOT_FOUND", "Task for duplicate mutation not found", status.HTTP_404_NOT_FOUND)
        return task_to_dict(task), receipt.revision, True

    existing = session.scalar(
        select(Task).where(Task.workspace_id == workspace.id, Task.id == mutation.entityId)
    )
    if mutation.op == "delete":
        if existing is None:
            fail("NOT_FOUND", "Task not found", status.HTTP_404_NOT_FOUND)
        if mutation.baseVersion and mutation.baseVersion != existing.version:
            fail("CONFLICT", "Task version is stale", status.HTTP_409_CONFLICT)
        task = soft_delete_task(session, workspace, existing, actor_id, device_id)
    else:
        if not mutation.entity:
            fail("VALIDATION", "Upsert mutation requires entity")
        entity = dict(mutation.entity)
        entity["id"] = mutation.entityId
        if existing is None:
            payload = TaskCreate.model_validate(entity)
            task = create_task(session, workspace, payload, actor_id, device_id)
        else:
            if mutation.baseVersion and mutation.baseVersion != existing.version:
                fail("CONFLICT", "Task version is stale", status.HTTP_409_CONFLICT)
            entity["version"] = mutation.baseVersion or existing.version
            payload = TaskPatch.model_validate(entity)
            task = update_task(session, workspace, existing, payload, actor_id, device_id)
    session.add(
        MutationReceipt(
            mutation_id=mutation.mutationId,
            workspace_id=workspace.id,
            device_id=device_id,
            revision=workspace.revision,
            created_at=utcnow(),
        )
    )
    session.flush()
    return task_to_dict(task), workspace.revision, False
