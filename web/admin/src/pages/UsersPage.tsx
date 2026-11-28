import { useQuery } from "@tanstack/react-query";
import { EyeOutlined, ReloadOutlined, SearchOutlined } from "@ant-design/icons";
import { Button, Card, DatePicker, Input, Select, Space, Table, Tag, Typography } from "antd";
import type { ColumnsType } from "antd/es/table";
import dayjs, { type Dayjs } from "dayjs";
import { useMemo } from "react";
import { useSearchParams, useNavigate } from "react-router-dom";
import { users } from "../api/client";
import type { AdminUser } from "../api/types";
import { ErrorBlock, LoadingBlock } from "../components/AsyncState";
import { PageHeader } from "../components/PageHeader";
import { StatusTag } from "../components/StatusTag";
import { formatDateTime } from "../lib/format";

const pageSize = 20;

export function UsersPage() {
  const navigate = useNavigate();
  const [params, setParams] = useSearchParams();
  const page = Math.max(1, Number(params.get("page") ?? "1"));
  const query = params.get("query") ?? "";
  const status = params.get("status") ?? "";
  const role = params.get("role") ?? "";
  const from = params.get("from") ?? "";
  const to = params.get("to") ?? "";
  const range = useMemo<[Dayjs, Dayjs] | null>(
    () => (from && to ? [dayjs(from), dayjs(to)] : null),
    [from, to]
  );
  const request = useQuery({
    queryKey: ["admin-users", page, query, status, role, from, to],
    queryFn: () =>
      users({
        page,
        pageSize,
        query: query || undefined,
        status: status || undefined,
        role: role || undefined,
        from: from || undefined,
        to: to || undefined
      })
  });

  const updateParam = (key: string, value: string) => {
    const next = new URLSearchParams(params);
    if (value) {
      next.set(key, value);
    } else {
      next.delete(key);
    }
    if (key !== "page") {
      next.set("page", "1");
    }
    setParams(next);
  };
  const updateRange = (values: [Dayjs | null, Dayjs | null] | null) => {
    const next = new URLSearchParams(params);
    if (values?.[0] && values[1]) {
      next.set("from", values[0].format("YYYY-MM-DD"));
      next.set("to", values[1].format("YYYY-MM-DD"));
    } else {
      next.delete("from");
      next.delete("to");
    }
    next.set("page", "1");
    setParams(next);
  };

  const columns: ColumnsType<AdminUser> = [
    {
      title: "用户",
      key: "user",
      fixed: "left",
      width: 250,
      render: (_, user) => (
        <div className="user-cell">
          <div className="user-avatar">{user.displayName.slice(0, 1)}</div>
          <div>
            <strong>{user.displayName}</strong>
            <span>{user.email}</span>
          </div>
        </div>
      )
    },
    {
      title: "角色",
      dataIndex: "instanceRole",
      width: 100,
      render: (value: string) =>
        value === "admin" ? <Tag color="blue">管理员</Tag> : <Tag>普通用户</Tag>
    },
    {
      title: "状态",
      dataIndex: "status",
      width: 100,
      render: (value: string) => <StatusTag status={value} />
    },
    {
      title: "工作区",
      dataIndex: "workspaceName",
      width: 160,
      ellipsis: true,
      responsive: ["xxl"]
    },
    {
      title: "注册时间",
      dataIndex: "createdAt",
      width: 150,
      render: (value: string) => formatDateTime(value)
    },
    {
      title: "最后登录",
      dataIndex: "lastLoginAt",
      width: 150,
      render: (value: string | null) => formatDateTime(value)
    },
    {
      title: "任务",
      dataIndex: "taskCount",
      width: 80,
      align: "right"
    },
    {
      title: "CLI 调用",
      dataIndex: "cliCallCount",
      width: 100,
      align: "right"
    },
    {
      title: "会话",
      dataIndex: "sessionCount",
      width: 80,
      align: "right",
      responsive: ["xxl"]
    },
    {
      title: "",
      key: "action",
      width: 64,
      render: (_, user) => (
        <Button
          type="text"
          icon={<EyeOutlined />}
          aria-label={`查看 ${user.email}`}
          onClick={() => navigate(`/admin/users/${encodeURIComponent(user.id)}`)}
        />
      )
    }
  ];

  return (
    <div className="page">
      <PageHeader
        eyebrow="INSTANCE / PEOPLE"
        title="用户"
        description="查看实例注册账号、工作区、活跃状态和 CLI 使用情况。"
        actions={
          <Button icon={<ReloadOutlined />} onClick={() => request.refetch()} loading={request.isFetching}>
            刷新
          </Button>
        }
      />
      <Card bordered={false} className="filter-panel">
        <Space wrap size={12}>
          <Input.Search
            key={query}
            allowClear
            defaultValue={query}
            prefix={<SearchOutlined />}
            placeholder="搜索邮箱或名称"
            onSearch={(value) => updateParam("query", value.trim())}
            style={{ width: 260 }}
          />
          <Select
            allowClear
            value={status || undefined}
            placeholder="账号状态"
            style={{ width: 140 }}
            options={[
              { value: "active", label: "正常" },
              { value: "disabled", label: "已禁用" }
            ]}
            onChange={(value) => updateParam("status", value ?? "")}
          />
          <Select
            allowClear
            value={role || undefined}
            placeholder="角色"
            style={{ width: 140 }}
            options={[
              { value: "admin", label: "管理员" },
              { value: "user", label: "普通用户" }
            ]}
            onChange={(value) => updateParam("role", value ?? "")}
          />
          <DatePicker.RangePicker
            value={range}
            onChange={updateRange}
            placeholder={["注册开始", "注册结束"]}
            presets={[
              { label: "最近 7 天", value: [dayjs().subtract(6, "day"), dayjs()] },
              { label: "最近 30 天", value: [dayjs().subtract(29, "day"), dayjs()] }
            ]}
          />
          {(query || status || role || from || to) && (
            <Button type="link" onClick={() => setParams(new URLSearchParams())}>
              清除筛选
            </Button>
          )}
        </Space>
      </Card>
      <Card bordered={false} className="panel table-panel">
        {request.error ? (
          <ErrorBlock error={request.error} />
        ) : request.isLoading || !request.data ? (
          <LoadingBlock rows={8} />
        ) : (
          <>
            <div className="table-caption">
              <Typography.Text type="secondary">
                共 {request.data.total.toLocaleString()} 个账号
              </Typography.Text>
            </div>
            <Table<AdminUser>
              rowKey="id"
              loading={request.isFetching}
              columns={columns}
              dataSource={request.data.items}
              scroll={{ x: 980 }}
              pagination={{
                current: request.data.page,
                pageSize: request.data.pageSize,
                total: request.data.total,
                showSizeChanger: false,
                onChange: (nextPage) => updateParam("page", String(nextPage))
              }}
            />
          </>
        )}
      </Card>
    </div>
  );
}
