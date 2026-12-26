import { useQuery } from "@tanstack/react-query";
import { Navigate, useLocation } from "react-router-dom";
import { Result, Spin } from "antd";
import type { ReactNode } from "react";
import { ApiError, currentSession } from "../api/client";

export function AdminGuard({ children }: { children: ReactNode }) {
  const location = useLocation();
  const sessionQuery = useQuery({
    queryKey: ["admin-session"],
    queryFn: currentSession
  });

  if (sessionQuery.isLoading) {
    return (
      <div className="full-screen-center">
        <Spin size="large" />
      </div>
    );
  }

  if (sessionQuery.error) {
    if (sessionQuery.error instanceof ApiError && sessionQuery.error.status === 401) {
      return <Navigate to="/admin/login" replace state={{ from: location.pathname }} />;
    }
    if (sessionQuery.error instanceof ApiError && sessionQuery.error.status === 403) {
      return (
        <Result
          status="403"
          title="没有管理权限"
          subTitle="当前账号不是实例管理员。"
        />
      );
    }
    return <Result status="error" title="无法连接管理后台" subTitle="请稍后重试或检查服务端状态。" />;
  }

  return <>{children}</>;
}
