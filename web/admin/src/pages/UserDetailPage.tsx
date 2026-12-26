import { useQuery } from "@tanstack/react-query";
import { ArrowLeftOutlined, ClockCircleOutlined, DesktopOutlined, ThunderboltOutlined } from "@ant-design/icons";
import { Button, Card, Descriptions, Empty, Space, Table, Tag, Typography } from "antd";
import type { ColumnsType } from "antd/es/table";
import { useNavigate, useParams } from "react-router-dom";
import { userDetail } from "../api/client";
import type { AuditItem } from "../api/types";
import { ErrorBlock, LoadingBlock } from "../components/AsyncState";
import { HTTPStatusTag, StatusTag } from "../components/StatusTag";
import { formatDateTime, formatDuration, shortID } from "../lib/format";

export function UserDetailPage() {
  const { id = "" } = useParams();
  const navigate = useNavigate();
  const request = useQuery({
    queryKey: ["admin-user", id],
    queryFn: () => userDetail(id),
    enabled: Boolean(id)
  });

  if (request.error) {
    return (
      <div className="page">
        <ErrorBlock error={request.error} title="无法加载用户" />
      </div>
    );
  }
  if (request.isLoading || !request.data) {
    return <div className="page"><LoadingBlock rows={10} /></div>;
  }
  const { user, sessions, recentAudit } = request.data;
  const sessionColumns: ColumnsType<(typeof sessions)[number]> = [
    { title: "设备", dataIndex: "deviceName", render: (value, row) => value || row.deviceId || "—" },
    { title: "设备 ID", dataIndex: "deviceId", render: (value) => value || "—" },
    { title: "创建", dataIndex: "createdAt", render: (value) => formatDateTime(value) },
    { title: "最近使用", dataIndex: "lastUsedAt", render: (value) => formatDateTime(value) },
    { title: "过期", dataIndex: "expiresAt", render: (value) => formatDateTime(value) },
    {
      title: "状态",
      dataIndex: "revokedAt",
      render: (value: string | null) => (value ? <Tag color="red">已撤销</Tag> : <Tag color="green">有效</Tag>)
    }
  ];
  const auditColumns: ColumnsType<AuditItem> = [
    { title: "时间", dataIndex: "occurredAt", render: (value) => formatDateTime(value) },
    { title: "命令", dataIndex: "command", render: (value) => <code>{value || "unknown"}</code> },
    { title: "设备", dataIndex: "deviceId", render: (value) => value || "—" },
    { title: "状态", dataIndex: "statusCode", render: (value) => <HTTPStatusTag status={value} /> },
    { title: "耗时", dataIndex: "durationMs", render: (value) => formatDuration(value) },
    {
      title: "请求 ID",
      dataIndex: "requestId",
      render: (value: string) => <Typography.Text copyable={{ text: value }}>{shortID(value)}</Typography.Text>
    }
  ];

  return (
    <div className="page">
      <div className="detail-back">
        <Button type="text" icon={<ArrowLeftOutlined />} onClick={() => navigate("/admin/users")}>
          返回用户列表
        </Button>
      </div>
      <div className="detail-heading">
        <div className="detail-avatar">{user.displayName.slice(0, 1)}</div>
        <div>
          <div className="eyebrow">USER / {user.id.slice(0, 12)}</div>
          <Typography.Title level={2}>{user.displayName}</Typography.Title>
          <Space size={8} wrap>
            <Typography.Text type="secondary">{user.email}</Typography.Text>
            <StatusTag status={user.status} />
            {user.instanceRole === "admin" && <Tag color="blue">实例管理员</Tag>}
          </Space>
        </div>
      </div>
      <Card bordered={false} className="panel metric-panel">
        <div className="inline-metrics">
          <div><ThunderboltOutlined /><span>CLI 调用</span><strong>{user.cliCallCount}</strong></div>
          <div><ClockCircleOutlined /><span>注册时间</span><strong>{formatDateTime(user.createdAt)}</strong></div>
          <div><DesktopOutlined /><span>有效会话</span><strong>{user.sessionCount}</strong></div>
          <div><span className="metric-glyph">#</span><span>任务数</span><strong>{user.taskCount}</strong></div>
        </div>
      </Card>
      <Card bordered={false} className="panel">
        <div className="panel-title"><span>账号信息</span><Typography.Text type="secondary">只读视图</Typography.Text></div>
        <Descriptions column={{ xs: 1, md: 2 }} bordered size="middle">
          <Descriptions.Item label="工作区">{user.workspaceName}</Descriptions.Item>
          <Descriptions.Item label="工作区 ID"><code>{user.workspaceId}</code></Descriptions.Item>
          <Descriptions.Item label="最后登录">{formatDateTime(user.lastLoginAt)}</Descriptions.Item>
          <Descriptions.Item label="最后活跃">{formatDateTime(user.lastActiveAt)}</Descriptions.Item>
          <Descriptions.Item label="用户 ID"><code>{user.id}</code></Descriptions.Item>
          <Descriptions.Item label="角色">{user.instanceRole === "admin" ? "实例管理员" : "普通用户"}</Descriptions.Item>
        </Descriptions>
      </Card>
      <Card bordered={false} className="panel table-panel">
        <div className="panel-title"><span>最近会话</span><Typography.Text type="secondary">最近 10 条</Typography.Text></div>
        {sessions.length ? <Table rowKey="id" size="middle" pagination={false} columns={sessionColumns} dataSource={sessions} scroll={{ x: 760 }} /> : <Empty description="暂无会话" />}
      </Card>
      <Card bordered={false} className="panel table-panel">
        <div className="panel-title"><span>最近调用</span><Typography.Text type="secondary">不显示任务正文</Typography.Text></div>
        {recentAudit.length ? <Table rowKey="id" size="middle" pagination={false} columns={auditColumns} dataSource={recentAudit} scroll={{ x: 760 }} /> : <Empty description="暂无调用记录" />}
      </Card>
    </div>
  );
}
