import { useQuery } from "@tanstack/react-query";
import {
  ApiOutlined,
  CheckCircleOutlined,
  ClockCircleOutlined,
  ReloadOutlined,
  TeamOutlined,
  ThunderboltOutlined,
  WarningOutlined
} from "@ant-design/icons";
import { Button, Card, DatePicker, Row, Col, Space, Table, Typography } from "antd";
import dayjs, { type Dayjs } from "dayjs";
import { useMemo } from "react";
import { useNavigate, useSearchParams } from "react-router-dom";
import { overview } from "../api/client";
import type { AuditItem } from "../api/types";
import { ErrorBlock, LoadingBlock } from "../components/AsyncState";
import { PageHeader } from "../components/PageHeader";
import { StatCard } from "../components/StatCard";
import { HTTPStatusTag } from "../components/StatusTag";
import { TrendChart } from "../components/TrendChart";
import { formatDateTime, formatDuration, formatPercent, shortID } from "../lib/format";

function defaultRange() {
  return {
    from: dayjs().subtract(6, "day").format("YYYY-MM-DD"),
    to: dayjs().format("YYYY-MM-DD")
  };
}

export function OverviewPage() {
  const navigate = useNavigate();
  const [params, setParams] = useSearchParams();
  const fallback = defaultRange();
  const from = params.get("from") ?? fallback.from;
  const to = params.get("to") ?? fallback.to;
  const query = useQuery({
    queryKey: ["admin-overview", from, to],
    queryFn: () => overview(from, to)
  });

  const ranges = useMemo<[Dayjs, Dayjs]>(() => [dayjs(from), dayjs(to)], [from, to]);
  const updateRange = (values: [Dayjs | null, Dayjs | null] | null) => {
    if (!values?.[0] || !values[1]) {
      return;
    }
    const next = new URLSearchParams(params);
    next.set("from", values[0].format("YYYY-MM-DD"));
    next.set("to", values[1].format("YYYY-MM-DD"));
    setParams(next);
  };

  const data = query.data;
  const errorColumns = [
    {
      title: "时间",
      dataIndex: "occurredAt",
      render: (value: string) => formatDateTime(value)
    },
    {
      title: "命令",
      dataIndex: "command",
      render: (value: string) => <code>{value || "unknown"}</code>
    },
    {
      title: "设备",
      dataIndex: "deviceId",
      render: (value: string) => value || "—"
    },
    {
      title: "状态",
      dataIndex: "statusCode",
      render: (value: number) => <HTTPStatusTag status={value} />
    },
    {
      title: "错误",
      dataIndex: "errorCode",
      render: (value: string) => value || "—"
    },
    {
      title: "耗时",
      dataIndex: "durationMs",
      render: (value: number) => formatDuration(value)
    },
    {
      title: "请求 ID",
      dataIndex: "requestId",
      render: (value: string) => <Typography.Text copyable={{ text: value }}>{shortID(value)}</Typography.Text>
    }
  ];

  return (
    <div className="page">
      <PageHeader
        eyebrow="INSTANCE / OVERVIEW"
        title="实例总览"
        description="注册、活跃和 Agent CLI 调用的运行事实。所有时间按实例时区展示。"
        actions={
          <Space wrap>
            <DatePicker.RangePicker
              allowClear={false}
              value={ranges}
              onChange={(values) => updateRange(values)}
              presets={[
                { label: "最近 7 天", value: [dayjs().subtract(6, "day"), dayjs()] },
                { label: "最近 30 天", value: [dayjs().subtract(29, "day"), dayjs()] },
                { label: "最近 90 天", value: [dayjs().subtract(89, "day"), dayjs()] }
              ]}
            />
            <Button
              icon={<ReloadOutlined />}
              onClick={() => query.refetch()}
              loading={query.isFetching}
            >
              刷新
            </Button>
          </Space>
        }
      />

      {query.error ? (
        <ErrorBlock error={query.error} />
      ) : query.isLoading || !data ? (
        <LoadingBlock rows={8} />
      ) : (
        <>
          <div className="range-note">
            <span>{data.range.from} 至 {data.range.to}</span>
            <span>时区：{data.range.timezone}</span>
          </div>
          <Row gutter={[16, 16]} className="stat-grid">
            <Col xs={24} sm={12} xl={6}>
              <StatCard
                label="注册用户"
                value={data.users.total.toLocaleString()}
                hint={`${data.users.new} 个新增 · ${data.users.active} 个活跃`}
                icon={<TeamOutlined />}
                tone="blue"
              />
            </Col>
            <Col xs={24} sm={12} xl={6}>
              <StatCard
                label="CLI 调用"
                value={data.cli.calls.toLocaleString()}
                hint={`${formatPercent(data.cli.successRate)} 成功`}
                icon={<ApiOutlined />}
                tone="green"
              />
            </Col>
            <Col xs={24} sm={12} xl={6}>
              <StatCard
                label="P95 耗时"
                value={formatDuration(data.cli.p95DurationMs)}
                hint={`P50 ${formatDuration(data.cli.p50DurationMs)}`}
                icon={<ClockCircleOutlined />}
                tone="amber"
              />
            </Col>
            <Col xs={24} sm={12} xl={6}>
              <StatCard
                label="活跃设备"
                value={data.cli.activeDevices.toLocaleString()}
                hint={`${data.users.disabled} 个账号已禁用`}
                icon={<ThunderboltOutlined />}
                tone="violet"
              />
            </Col>
          </Row>

          <Row gutter={[16, 16]} className="chart-grid">
            <Col xs={24} xl={16}>
              <Card
                bordered={false}
                className="panel"
                title={
                  <div className="panel-title">
                    <span>运行趋势</span>
                    <Typography.Text type="secondary">注册与 CLI 调用</Typography.Text>
                  </div>
                }
              >
                <TrendChart
                  dates={data.series.registrations.map((item) => item.date)}
                  registrations={data.series.registrations.map((item) => item.count)}
                  calls={data.series.cliCalls.map((item) => item.count)}
                  errors={data.series.cliCalls.map((item) => item.errors)}
                />
              </Card>
            </Col>
            <Col xs={24} xl={8}>
              <Card bordered={false} className="panel quick-facts">
                <div className="panel-title">
                  <span>运行快照</span>
                  <Typography.Text type="secondary">当前筛选范围</Typography.Text>
                </div>
                <div className="fact-list">
                  <div>
                    <CheckCircleOutlined className="fact-green" />
                    <span>成功调用</span>
                    <strong>{Math.round(data.cli.calls * data.cli.successRate).toLocaleString()}</strong>
                  </div>
                  <div>
                    <WarningOutlined className="fact-red" />
                    <span>失败调用</span>
                    <strong>{(data.cli.calls - Math.round(data.cli.calls * data.cli.successRate)).toLocaleString()}</strong>
                  </div>
                  <div>
                    <ApiOutlined className="fact-blue" />
                    <span>活跃用户</span>
                    <strong>{data.users.active.toLocaleString()}</strong>
                  </div>
                  <div>
                    <TeamOutlined className="fact-violet" />
                    <span>新增注册</span>
                    <strong>{data.users.new.toLocaleString()}</strong>
                  </div>
                </div>
              </Card>
            </Col>
          </Row>

          <Card
            bordered={false}
            className="panel table-panel"
            title={
              <div className="panel-title">
                <span>最近失败</span>
                <Typography.Text type="secondary">
                  {data.recentErrors.length ? "按发生时间倒序" : "当前范围内没有失败调用"}
                </Typography.Text>
              </div>
            }
            extra={
              <Button type="link" onClick={() => navigate("/admin/cli-invocations?status=error")}>
                查看全部
              </Button>
            }
          >
            {data.recentErrors.length ? (
              <Table<AuditItem>
                rowKey="id"
                size="middle"
                pagination={false}
                columns={errorColumns}
                dataSource={data.recentErrors}
                scroll={{ x: 900 }}
              />
            ) : (
              <div className="inline-empty">没有需要处理的失败调用。</div>
            )}
          </Card>
        </>
      )}
    </div>
  );
}
