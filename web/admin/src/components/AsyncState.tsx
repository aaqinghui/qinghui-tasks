import { Alert, Empty, Skeleton } from "antd";
import type { ReactNode } from "react";
import { ApiError } from "../api/client";

export function LoadingBlock({ rows = 5 }: { rows?: number }) {
  return (
    <div className="loading-block">
      <Skeleton active paragraph={{ rows }} />
    </div>
  );
}

export function ErrorBlock({ error, title = "加载失败" }: { error: unknown; title?: string }) {
  const detail =
    error instanceof ApiError
      ? `${error.message}${error.requestId ? `（requestId: ${error.requestId}）` : ""}`
      : "请稍后重试，或联系实例管理员检查服务状态。";
  return <Alert type="error" showIcon message={title} description={detail} className="state-alert" />;
}

export function EmptyBlock({ description = "暂无数据" }: { description?: string }) {
  return (
    <Empty
      image={Empty.PRESENTED_IMAGE_SIMPLE}
      description={description}
      className="empty-block"
    />
  );
}

export function InlineMetric({ label, value }: { label: string; value: ReactNode }) {
  return (
    <div className="inline-metric">
      <span>{label}</span>
      <strong>{value}</strong>
    </div>
  );
}
