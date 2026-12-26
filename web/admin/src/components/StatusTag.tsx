import { Tag } from "antd";

export function StatusTag({ status }: { status: string }) {
  const normalized = status.toLowerCase();
  if (normalized === "active" || normalized === "admin") {
    return <Tag color="green">{normalized === "admin" ? "管理员" : "正常"}</Tag>;
  }
  if (normalized === "disabled") {
    return <Tag color="red">已禁用</Tag>;
  }
  return <Tag>{status || "未知"}</Tag>;
}

export function HTTPStatusTag({ status }: { status: number }) {
  if (status >= 500) {
    return <Tag color="red">{status}</Tag>;
  }
  if (status >= 400) {
    return <Tag color="orange">{status}</Tag>;
  }
  return <Tag color="green">{status}</Tag>;
}
