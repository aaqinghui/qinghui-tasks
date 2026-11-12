from __future__ import annotations

import os
from dataclasses import dataclass


@dataclass(frozen=True)
class Settings:
    database_url: str
    api_token: str
    workspace_id: str
    timezone: str

    @classmethod
    def from_env(cls) -> "Settings":
        token = os.getenv("QINGHUI_API_TOKEN", "").strip()
        if not token:
            raise RuntimeError("QINGHUI_API_TOKEN must be set")
        return cls(
            database_url=os.getenv("QINGHUI_DATABASE_URL", "sqlite:///./data/qinghui.db"),
            api_token=token,
            workspace_id=os.getenv("QINGHUI_WORKSPACE_ID", "ws_default"),
            timezone=os.getenv("QINGHUI_TIMEZONE", "Asia/Shanghai"),
        )
