// Authenticated admin shell: navigation, current-session query and logout. Route guards live
// in the router; this layout assumes a session exists and clears the query cache on logout so
// the next account cannot read the previous one's cached lists.
import {
  AppstoreOutlined,
  AuditOutlined,
  LogoutOutlined,
  MoonOutlined,
  SunOutlined,
  TeamOutlined
} from "@ant-design/icons";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Avatar, Button, Layout, Menu, Space, Tooltip, Typography } from "antd";
import { Outlet, useLocation, useNavigate } from "react-router-dom";
import { currentSession, logout } from "../api/client";
import { useThemeMode } from "./theme";

const { Sider, Content, Header } = Layout;

const navigation = [
  { key: "/admin", icon: <AppstoreOutlined />, label: "总览" },
  { key: "/admin/users", icon: <TeamOutlined />, label: "用户" },
  { key: "/admin/cli-invocations", icon: <AuditOutlined />, label: "CLI 调用" }
];

export function AdminLayout() {
  const navigate = useNavigate();
  const location = useLocation();
  const queryClient = useQueryClient();
  const { dark, toggle } = useThemeMode();
  const sessionQuery = useQuery({
    queryKey: ["admin-session"],
    queryFn: currentSession,
    staleTime: 60_000
  });
  const logoutMutation = useMutation({
    mutationFn: logout,
    onSuccess: () => {
      queryClient.clear();
      navigate("/admin/login", { replace: true });
    }
  });

  const selectedKey =
    navigation
      .map((item) => item.key)
      .filter((key) => location.pathname === key || location.pathname.startsWith(`${key}/`))
      .sort((a, b) => b.length - a.length)[0] ?? "/admin";
  const user = sessionQuery.data?.user;

  return (
    <Layout className="admin-shell">
      <Sider className="admin-sider" width={232} breakpoint="lg" collapsedWidth={72}>
        <div className="brand-lockup">
          <div className="brand-mark">清</div>
          <div className="brand-copy">
            <strong>清辉清单</strong>
            <span>管理后台</span>
          </div>
        </div>
        <Menu
          mode="inline"
          selectedKeys={[selectedKey]}
          items={navigation}
          onClick={({ key }) => navigate(key)}
          className="admin-menu"
        />
        <div className="sider-footer">
          <span>实例运维与审计</span>
          <span className="version-pill">v0.3</span>
        </div>
      </Sider>
      <Layout>
        <Header className="admin-header">
          <div className="header-context">
            <Typography.Text type="secondary">清辉清单</Typography.Text>
            <Typography.Text className="header-separator">/</Typography.Text>
            <Typography.Text strong>管理后台</Typography.Text>
          </div>
          <Space size={12}>
            <Tooltip title={dark ? "切换浅色模式" : "切换深色模式"}>
              <Button
                type="text"
                icon={dark ? <SunOutlined /> : <MoonOutlined />}
                onClick={toggle}
                aria-label="切换主题"
              />
            </Tooltip>
            {user && (
              <div className="admin-user">
                <Avatar className="admin-avatar">{user.displayName.slice(0, 1)}</Avatar>
                <div className="admin-user-meta">
                  <strong>{user.displayName}</strong>
                  <span>{user.email}</span>
                </div>
              </div>
            )}
            <Tooltip title="退出登录">
              <Button
                type="text"
                icon={<LogoutOutlined />}
                loading={logoutMutation.isPending}
                onClick={() => logoutMutation.mutate()}
                aria-label="退出登录"
              />
            </Tooltip>
          </Space>
        </Header>
        <Content className="admin-content">
          <Outlet />
        </Content>
      </Layout>
    </Layout>
  );
}
