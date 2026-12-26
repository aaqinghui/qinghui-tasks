import { useQuery } from "@tanstack/react-query";
import { ReloadOutlined, SearchOutlined } from "@ant-design/icons";
import { Button, Card, DatePicker, Descriptions, Drawer, Input, Select, Space, Table, Tag, Typography } from "antd";
import type { ColumnsType } from "antd/es/table";
import dayjs, { type Dayjs } from "dayjs";
import { useMemo, useState } from "react";
import { useSearchParams } from "react-router-dom";
import { cliInvocations, metaFilters } from "../api/client";
import type { AuditItem } from "../api/types";
import { ErrorBlock, LoadingBlock } from "../components/AsyncState";
import { PageHeader } from "../components/PageHeader";
import { HTTPStatusTag } from "../components/StatusTag";
import { formatDateTime, formatDuration, shortID } from "../lib/format";

const pageSize = 20;

function defaultRange() {
  return {
    from: dayjs().subtract(6, "day").format("YYYY-MM-DD"),
    to: dayjs().format("YYYY-MM-DD")
  };
}

export function CliInvocationsPage() {
  const [params, setParams] = useSearchParams();
  const fallback = defaultRange();
  const from = params.get("from") ?? fallback.from;
  const to = params.get("to") ?? fallback.to;
  const page = Math.max(1, Number(params.get("page") ?? "1"));
  const userId = params.get("userId") ?? "";
  const deviceId = params.get("deviceId") ?? "";
  const command = params.get("command") ?? "";
  const status = (params.get("status") ?? "") as "" | "success" | "error";
  const errorCode = params.get("errorCode") ?? "";
  const [selected, setSelected] = useState<AuditItem | null>(null);
  const request = useQuery({
    queryKey: ["admin-cli-invocations", from, to, page, userId, deviceId, command, status, errorCode],
    queryFn: () =>
      cliInvocations({
        from,
        to,
        page,
        pageSize,
        userId: userId || undefined,
        deviceId: deviceId || undefined,
        command: command || undefined,
        status: status || undefined,
        errorCode: errorCode || undefined
      })
  });
  const filters = useQuery({
    queryKey: ["admin-meta-filters"],
    queryFn: metaFilters,
    staleTime: 60_000
  });

  const update = (key: string, value: string) => {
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
    if (!values?.[0] || !values[1]) {
      return;
    }
    const next = new URLSearchParams(params);
    next.set("from", values[0].format("YYYY-MM-DD"));
    next.set("to", values[1].format("YYYY-MM-DD"));
    next.set("page", "1");
    setParams(next);
  };

  const range = useMemo<[Dayjs, Dayjs]>(() => [dayjs(from), dayjs(to)], [from, to]);
  const columns: ColumnsType<AuditItem> = [
    {
      title: "时间",
      dataIndex: "occurredAt",
      width: 160,
      render: (value) => formatDateTime(value)
    },
    {
      title: "命令",
      dataIndex: "command",
      width: 150,
      render: (value) => <code>{value || "unknown"}</code>
    },
    {
      title: "用户",
      dataIndex: "userEmail",
      width: 190,
      render: (value, row) => value ? (
        <div className="table-user"><span>{value}</span><small>{shortID(row.userId)}</small></div>
      ) : shortID(row.userId) || "—"
    },
    { title: "设备", dataIndex: "deviceId", width: 160, render: (value) => value || "—" },
    { title: "版本", dataIndex: "clientVersion", width: 80, render: (value) => value || "—" },
    { title: "状态", dataIndex: "statusCode", width: 80, render: (value) => <HTTPStatusTag status={value} /> },
    { title: "耗时", dataIndex: "durationMs", width: 90, render: (value) => formatDuration(value) },
    {
      title: "请求 ID",
      dataIndex: "requestId",
      width: 130,
      render: (value) => <Typography.Text copyable={{ text: value }}>{shortID(value)}</Typography.Text>
    }
  ];

  return (
    <div className="page">
      <PageHeader
        eyebrow="INSTANCE / CLI AUDIT"
        title="CLI 调用"
        description="追踪到达服务端的 Agent 调用。审计只保留调用元数据，不保存任务正文或自然语言原文。"
        actions={
          <Button icon={<ReloadOutlined />} onClick={() => request.refetch()} loading={request.isFetching}>
            刷新
          </Button>
        }
      />
      <Card bordered={false} className="filter-panel">
        <Space wrap size={12}>
          <DatePicker.RangePicker
            allowClear={false}
            value={range}
            onChange={updateRange}
            presets={[
              { label: "今天", value: [dayjs(), dayjs()] },
              { label: "最近 7 天", value: [dayjs().subtract(6, "day"), dayjs()] },
              { label: "最近 30 天", value: [dayjs().subtract(29, "day"), dayjs()] }
            ]}
          />
          <Input
            key={`user-${userId}`}
            allowClear
            defaultValue={userId}
            prefix={<SearchOutlined />}
            placeholder="用户 ID"
            style={{ width: 190 }}
            onBlur={(event) => update("userId", event.target.value.trim())}
            onPressEnter={(event) => update("userId", event.currentTarget.value.trim())}
          />
          <Select
            allowClear
            value={command || undefined}
            placeholder="命令"
            style={{ width: 170 }}
            loading={filters.isLoading}
            options={(filters.data?.commands ?? []).map((value) => ({ value, label: value }))}
            onChange={(value) => update("command", value ?? "")}
          />
          <Select
            allowClear
            value={deviceId || undefined}
            placeholder="设备"
            style={{ width: 190 }}
            loading={filters.isLoading}
            options={(filters.data?.devices ?? []).map((value) => ({ value, label: value }))}
            onChange={(value) => update("deviceId", value ?? "")}
          />
          <Select
            allowClear
            value={status || undefined}
            placeholder="结果"
            style={{ width: 120 }}
            options={[
              { value: "success", label: "成功" },
              { value: "error", label: "失败" }
            ]}
            onChange={(value) => update("status", value ?? "")}
          />
          <Select
            allowClear
            value={errorCode || undefined}
            placeholder="错误码"
            style={{ width: 150 }}
            options={(filters.data?.errorCodes ?? []).map((value) => ({ value, label: value }))}
            onChange={(value) => update("errorCode", value ?? "")}
          />
        </Space>
      </Card>
      <Card bordered={false} className="panel table-panel">
        {request.error ? (
          <ErrorBlock error={request.error} />
        ) : request.isLoading || !request.data ? (
          <LoadingBlock rows={9} />
        ) : (
          <>
            <div className="table-caption">
              <Typography.Text type="secondary">共 {request.data.total.toLocaleString()} 条调用</Typography.Text>
              <Typography.Text type="secondary">点击行查看请求元数据</Typography.Text>
            </div>
            <Table<AuditItem>
              rowKey="id"
              loading={request.isFetching}
              columns={columns}
              dataSource={request.data.items}
              scroll={{ x: 1040 }}
              onRow={(row) => ({ onClick: () => setSelected(row), className: "clickable-row" })}
              pagination={{
                current: request.data.page,
                pageSize: request.data.pageSize,
                total: request.data.total,
                showSizeChanger: false,
                onChange: (nextPage) => update("page", String(nextPage))
              }}
            />
          </>
        )}
      </Card>
      <Drawer
        title="调用详情"
        width={520}
        open={Boolean(selected)}
        onClose={() => setSelected(null)}
      >
        {selected && (
          <div className="audit-detail">
            <div className="audit-detail-status">
              <HTTPStatusTag status={selected.statusCode} />
              {selected.errorCode && <Tag color="orange">{selected.errorCode}</Tag>}
              <span>{formatDuration(selected.durationMs)}</span>
            </div>
            <Descriptions column={1} bordered size="small">
              <Descriptions.Item label="发生时间">{formatDateTime(selected.occurredAt)}</Descriptions.Item>
              <Descriptions.Item label="命令"><code>{selected.command || "unknown"}</code></Descriptions.Item>
              <Descriptions.Item label="请求"><code>{selected.method} {selected.route}</code></Descriptions.Item>
              <Descriptions.Item label="用户">{selected.userEmail || selected.userId || "—"}</Descriptions.Item>
              <Descriptions.Item label="工作区">{selected.workspaceId || "—"}</Descriptions.Item>
              <Descriptions.Item label="设备">{selected.deviceId || "—"}</Descriptions.Item>
              <Descriptions.Item label="客户端">{selected.clientKind} {selected.clientVersion || ""}</Descriptions.Item>
              <Descriptions.Item label="请求 ID">
                <Typography.Text copyable={{ text: selected.requestId }}>{selected.requestId}</Typography.Text>
              </Descriptions.Item>
            </Descriptions>
            <div className="audit-privacy-note">
              审计记录不包含任务标题、备注、自然语言原文、请求体、查询串、密码或 token。
            </div>
          </div>
        )}
      </Drawer>
    </div>
  );
}
