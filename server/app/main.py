from __future__ import annotations

from contextlib import asynccontextmanager
from datetime import datetime, timezone
import hashlib
from typing import Iterator

from fastapi import Depends, FastAPI, Header, HTTPException, Query, Request, Response
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from .config import Settings
from .database import build_engine, build_session_factory, ensure_schema
from .models import Base, Project, SavedFilter, SyncChange, Task, Workspace
from .schemas import (
    AgentCommandRequest,
    CompleteRequest,
    FilterSyncRequest,
    MoveRequest,
    SyncPullRequest,
    SyncPushRequest,
    TaskCreate,
    TaskPatch,
)
from .security import require_token
from .service import (
    apply_sync_mutation,
    create_task,
    ensure_workspace,
    find_task,
    list_tasks,
    metadata_to_dict,
    seed_defaults,
    soft_delete_task,
    task_to_dict,
    update_task,
    utcnow,
)


def create_app(
    settings: Settings | None = None,
    *,
    database_url: str | None = None,
    api_token: str | None = None,
) -> FastAPI:
    if settings is None:
        if database_url is not None or api_token is not None:
            settings = Settings(
                database_url=database_url or "sqlite:///./data/qinghui.db",
                api_token=api_token or "test-token",
                workspace_id="ws_default",
                timezone="Asia/Shanghai",
            )
        else:
            settings = Settings.from_env()
    engine = build_engine(settings.database_url)
    session_factory = build_session_factory(engine)

    @asynccontextmanager
    async def lifespan(app: FastAPI):
        Base.metadata.create_all(engine)
        ensure_schema(engine)
        with session_factory() as session:
            seed_defaults(session, settings.workspace_id)
        yield
        engine.dispose()

    app = FastAPI(title="Qinghui Tasks API", version="1.0.0", lifespan=lifespan)
    app.state.settings = settings
    app.state.engine = engine
    app.state.session_factory = session_factory

    @app.exception_handler(HTTPException)
    async def http_error(_: Request, exc: HTTPException) -> JSONResponse:
        detail = exc.detail
        if isinstance(detail, dict) and "code" in detail:
            body = {"error": detail}
        else:
            body = {"error": {"code": "INTERNAL", "message": str(detail)}}
        return JSONResponse(status_code=exc.status_code, content=body, headers=exc.headers)

    @app.exception_handler(RequestValidationError)
    async def validation_error(_: Request, exc: RequestValidationError) -> JSONResponse:
        return JSONResponse(
            status_code=400,
            content={
                "error": {
                    "code": "VALIDATION",
                    "message": "Request validation failed",
                    "fields": exc.errors(),
                }
            },
        )

    def get_db(request: Request) -> Iterator[Session]:
        session = request.app.state.session_factory()
        try:
            yield session
        finally:
            session.close()

    def workspace_for(request: Request, session: Session) -> Workspace:
        return ensure_workspace(session, request.app.state.settings.workspace_id)

    def idempotent_task_id(workspace_id: str, key: str) -> str:
        digest = hashlib.sha256(f"{workspace_id}:{key}".encode("utf-8")).hexdigest()
        return f"task_{digest[:24]}"

    @app.get("/health")
    def health() -> dict[str, str]:
        return {"status": "ok"}

    @app.get("/v1/me", dependencies=[Depends(require_token)])
    def me(request: Request, session: Session = Depends(get_db)) -> dict:
        workspace = workspace_for(request, session)
        return {
            "userId": "owner",
            "workspaceId": workspace.id,
            "workspaceName": workspace.name,
            "revision": workspace.revision,
            "scopes": ["tasks:read", "tasks:write", "sync"],
        }

    @app.get("/v1/metadata", dependencies=[Depends(require_token)])
    def metadata(request: Request, session: Session = Depends(get_db)) -> dict:
        workspace = workspace_for(request, session)
        return metadata_to_dict(session, workspace)

    @app.post("/v1/filters/sync", dependencies=[Depends(require_token)])
    def sync_filters(
        payload: FilterSyncRequest,
        request: Request,
        session: Session = Depends(get_db),
    ) -> dict:
        workspace = workspace_for(request, session)
        rows = list(
            session.scalars(
                select(SavedFilter).where(SavedFilter.workspace_id == workspace.id)
            )
        )
        by_id = {row.id: row for row in rows}
        changed = False
        for item in payload.filters:
            incoming = (
                datetime.fromtimestamp(item.updatedAt / 1000, tz=timezone.utc)
                if item.updatedAt > 0
                else utcnow()
            )
            row = by_id.get(item.id)
            if row is None:
                row = SavedFilter(
                    id=item.id,
                    workspace_id=workspace.id,
                    name=item.name,
                    criteria_json=item.criteria,
                    version=max(1, item.version),
                    created_at=incoming,
                    updated_at=incoming,
                    deleted_at=incoming if item.deleted else None,
                )
                session.add(row)
                by_id[row.id] = row
                changed = True
            else:
                existing_updated = row.updated_at
                if existing_updated.tzinfo is None:
                    existing_updated = existing_updated.replace(tzinfo=timezone.utc)
                if incoming >= existing_updated:
                    row.name = item.name
                    row.criteria_json = item.criteria
                    row.version = max(row.version + 1, item.version)
                    row.updated_at = incoming
                    row.deleted_at = incoming if item.deleted else None
                    changed = True
        if changed:
            workspace.revision += 1
            workspace.updated_at = utcnow()
        session.commit()
        return {
            "revision": workspace.revision,
            "filters": [
                {
                    "id": row.id,
                    "name": row.name,
                    "criteria": row.criteria_json,
                    "updatedAt": int(row.updated_at.timestamp() * 1000),
                    "version": row.version,
                    "deleted": row.deleted_at is not None,
                }
                for row in sorted(by_id.values(), key=lambda item: (item.name, item.id))
            ],
        }

    @app.get("/v1/tasks", dependencies=[Depends(require_token)])
    def tasks(
        request: Request,
        projectId: str | None = None,
        categoryId: str | None = None,
        fromDate: str | None = Query(default=None, alias="from"),
        toDate: str | None = Query(default=None, alias="to"),
        completed: bool | None = None,
        q: str | None = None,
        limit: int = Query(default=200, ge=1, le=1000),
        session: Session = Depends(get_db),
    ) -> dict:
        workspace = workspace_for(request, session)
        rows = list_tasks(
            session,
            workspace.id,
            project_id=projectId,
            category_id=categoryId,
            date_from=fromDate,
            date_to=toDate,
            completed=completed,
            query=q,
            limit=limit,
        )
        return {"tasks": [task_to_dict(task) for task in rows], "revision": workspace.revision}

    @app.get("/v1/tasks/{task_id}", dependencies=[Depends(require_token)])
    def task_detail(request: Request, task_id: str, session: Session = Depends(get_db)) -> dict:
        workspace = workspace_for(request, session)
        task = find_task(session, workspace.id, task_id)
        return {"task": task_to_dict(task), "revision": workspace.revision}

    @app.post("/v1/tasks", status_code=201, dependencies=[Depends(require_token)])
    def create(
        payload: TaskCreate,
        request: Request,
        x_device_id: str | None = Header(default=None, alias="X-Device-Id"),
        idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"),
        session: Session = Depends(get_db),
    ) -> dict:
        workspace = workspace_for(request, session)
        if idempotency_key:
            task_id = payload.id or idempotent_task_id(workspace.id, idempotency_key)
            existing = session.get(Task, task_id)
            if existing is not None and existing.workspace_id == workspace.id:
                return {"task": task_to_dict(existing), "revision": workspace.revision}
            payload = payload.model_copy(update={"id": task_id})
        task = create_task(session, workspace, payload, "api", x_device_id or "api")
        session.commit()
        return {"task": task_to_dict(task), "revision": workspace.revision}

    @app.patch("/v1/tasks/{task_id}", dependencies=[Depends(require_token)])
    def patch(
        task_id: str,
        payload: TaskPatch,
        request: Request,
        x_device_id: str | None = Header(default=None, alias="X-Device-Id"),
        session: Session = Depends(get_db),
    ) -> dict:
        workspace = workspace_for(request, session)
        task = find_task(session, workspace.id, task_id)
        updated = update_task(session, workspace, task, payload, "api", x_device_id or "api")
        session.commit()
        return {"task": task_to_dict(updated), "revision": workspace.revision}

    @app.post("/v1/tasks/{task_id}/complete", dependencies=[Depends(require_token)])
    def complete(
        task_id: str,
        payload: CompleteRequest,
        request: Request,
        x_device_id: str | None = Header(default=None, alias="X-Device-Id"),
        session: Session = Depends(get_db),
    ) -> dict:
        workspace = workspace_for(request, session)
        task = find_task(session, workspace.id, task_id)
        updated = update_task(
            session,
            workspace,
            task,
            TaskPatch(completed=payload.completed, version=payload.version),
            "api",
            x_device_id or "api",
        )
        session.commit()
        return {"task": task_to_dict(updated), "revision": workspace.revision}

    @app.post("/v1/tasks/{task_id}/move", dependencies=[Depends(require_token)])
    def move(
        task_id: str,
        payload: MoveRequest,
        request: Request,
        x_device_id: str | None = Header(default=None, alias="X-Device-Id"),
        session: Session = Depends(get_db),
    ) -> dict:
        workspace = workspace_for(request, session)
        task = find_task(session, workspace.id, task_id)
        updated = update_task(
            session,
            workspace,
            task,
            TaskPatch(projectId=payload.projectId, version=payload.version),
            "api",
            x_device_id or "api",
        )
        session.commit()
        return {"task": task_to_dict(updated), "revision": workspace.revision}

    @app.delete("/v1/tasks/{task_id}", status_code=204, dependencies=[Depends(require_token)])
    def delete(
        task_id: str,
        request: Request,
        version: int | None = None,
        x_device_id: str | None = Header(default=None, alias="X-Device-Id"),
        session: Session = Depends(get_db),
    ) -> Response:
        workspace = workspace_for(request, session)
        task = find_task(session, workspace.id, task_id)
        soft_delete_task(session, workspace, task, "api", x_device_id or "api", version)
        session.commit()
        return Response(status_code=204)

    @app.post("/v1/sync/pull", dependencies=[Depends(require_token)])
    def sync_pull(
        payload: SyncPullRequest,
        request: Request,
        session: Session = Depends(get_db),
    ) -> dict:
        workspace = workspace_for(request, session)
        rows = list(
            session.scalars(
                select(SyncChange)
                .where(
                    SyncChange.workspace_id == workspace.id,
                    SyncChange.revision > payload.sinceRevision,
                )
                .order_by(SyncChange.revision)
                .limit(payload.limit)
            )
        )
        has_more = len(rows) == payload.limit
        return {
            "revision": rows[-1].revision if rows else workspace.revision,
            "changes": [
                {
                    "revision": row.revision,
                    "entityType": row.entity_type,
                    "entityId": row.entity_id,
                    "operation": row.operation,
                    "entity": row.payload_json,
                    "entityVersion": row.entity_version,
                }
                for row in rows
            ],
            "hasMore": has_more,
            "nextCursor": str(rows[-1].revision) if rows else str(payload.sinceRevision),
        }

    @app.post("/v1/sync/push", dependencies=[Depends(require_token)])
    def sync_push(
        payload: SyncPushRequest,
        request: Request,
        x_device_id: str | None = Header(default=None, alias="X-Device-Id"),
        session: Session = Depends(get_db),
    ) -> dict:
        workspace = workspace_for(request, session)
        device_id = x_device_id or payload.deviceId
        accepted: list[str] = []
        duplicates: list[str] = []
        entities: list[dict] = []
        for mutation in payload.mutations:
            entity, _, duplicate = apply_sync_mutation(
                session,
                workspace,
                mutation,
                "api",
                device_id,
            )
            entities.append(entity)
            if duplicate:
                duplicates.append(mutation.mutationId)
            else:
                accepted.append(mutation.mutationId)
        session.commit()
        return {
            "revision": workspace.revision,
            "accepted": accepted,
            "duplicates": duplicates,
            "conflicts": [],
            "entities": entities,
        }

    @app.post("/v1/agent/commands", dependencies=[Depends(require_token)])
    def agent_command(
        payload: AgentCommandRequest,
        request: Request,
        x_device_id: str | None = Header(default=None, alias="X-Device-Id"),
        session: Session = Depends(get_db),
    ) -> dict:
        from .quick_add import parse_quick_add

        parsed = parse_quick_add(payload.text, payload.timezone)
        workspace = workspace_for(request, session)
        project_id = "inbox"
        if parsed.project_name:
            project = session.scalar(
                select(Project).where(
                    Project.workspace_id == workspace.id,
                    Project.deleted_at.is_(None),
                    or_(
                        Project.id == parsed.project_name,
                        Project.name == parsed.project_name,
                    ),
                )
            )
            if project:
                project_id = project.id
        if payload.dryRun:
            return {
                "command": "create_task",
                "confirmation": parsed.confirmation,
                "task": None,
                "parsed": parsed.to_dict(),
            }
        task_create = parsed.to_task_create(project_id)
        if payload.idempotencyKey:
            task_id = idempotent_task_id(workspace.id, payload.idempotencyKey)
            existing = session.get(Task, task_id)
            if existing is not None and existing.workspace_id == workspace.id:
                return {
                    "command": "create_task",
                    "confirmation": f"已存在：{existing.title}",
                    "task": task_to_dict(existing),
                    "parsed": parsed.to_dict(),
                    "warnings": [],
                }
            task_create = task_create.model_copy(update={"id": task_id})
        task = create_task(
            session,
            workspace,
            task_create,
            "agent",
            x_device_id or "agent",
        )
        session.commit()
        return {
            "command": "create_task",
            "confirmation": f"已创建：{parsed.confirmation}",
            "task": task_to_dict(task),
            "parsed": parsed.to_dict(),
            "warnings": [],
        }

    return app
