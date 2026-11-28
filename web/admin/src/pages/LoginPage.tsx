import { useMutation, useQueryClient } from "@tanstack/react-query";
import { ArrowRightOutlined, LockOutlined, MailOutlined } from "@ant-design/icons";
import { Alert, Button, Card, Form, Input, Typography } from "antd";
import { useLocation, useNavigate } from "react-router-dom";
import { login } from "../api/client";

type LoginValues = { email: string; password: string };

export function LoginPage() {
  const navigate = useNavigate();
  const location = useLocation();
  const queryClient = useQueryClient();
  const mutation = useMutation({
    mutationFn: ({ email, password }: LoginValues) => login(email, password),
    onSuccess: (session) => {
      queryClient.setQueryData(["admin-session"], session);
      const target =
        typeof location.state === "object" &&
        location.state &&
        "from" in location.state &&
        typeof location.state.from === "string"
          ? location.state.from
          : "/admin";
      navigate(target, { replace: true });
    }
  });

  return (
    <main className="login-page">
      <section className="login-story">
        <div className="story-brand">
          <div className="brand-mark large">清</div>
          <span>清辉清单</span>
        </div>
        <div className="story-copy">
          <span className="eyebrow">OPERATIONS / 01</span>
          <Typography.Title>把每一次调用，变成可解释的事实。</Typography.Title>
          <Typography.Paragraph>
            查看实例注册、活跃状态和 Agent CLI 调用。这里只展示运行所需的信息，不泄露任务正文、凭据或个人日程。
          </Typography.Paragraph>
        </div>
        <div className="story-metrics">
          <div>
            <strong>可追踪</strong>
            <span>请求 ID、命令、设备与耗时</span>
          </div>
          <div>
            <strong>可审计</strong>
            <span>管理访问和失败调用都有记录</span>
          </div>
          <div>
            <strong>可控</strong>
            <span>单实例、单数据库、单部署包</span>
          </div>
        </div>
      </section>
      <section className="login-panel">
        <Card className="login-card" bordered={false}>
          <div className="login-heading">
            <span className="eyebrow">管理员登录</span>
            <Typography.Title level={2}>欢迎回来</Typography.Title>
            <Typography.Paragraph type="secondary">
              使用实例管理员账号进入清辉清单管理后台。
            </Typography.Paragraph>
          </div>
          {mutation.error && (
            <Alert
              className="login-error"
              type="error"
              showIcon
              message="登录失败"
              description={mutation.error.message}
            />
          )}
          <Form<LoginValues>
            layout="vertical"
            requiredMark={false}
            onFinish={(values) => mutation.mutate(values)}
          >
            <Form.Item
              label="邮箱"
              name="email"
              rules={[{ required: true, message: "请输入邮箱" }, { type: "email", message: "邮箱格式不正确" }]}
            >
              <Input size="large" prefix={<MailOutlined />} placeholder="owner@example.com" autoComplete="email" />
            </Form.Item>
            <Form.Item label="密码" name="password" rules={[{ required: true, message: "请输入密码" }]}>
              <Input.Password
                size="large"
                prefix={<LockOutlined />}
                placeholder="输入管理员密码"
                autoComplete="current-password"
              />
            </Form.Item>
            <Button
              type="primary"
              htmlType="submit"
              size="large"
              block
              loading={mutation.isPending}
              icon={<ArrowRightOutlined />}
              iconPosition="end"
            >
              进入管理后台
            </Button>
          </Form>
          <Typography.Text type="secondary" className="login-footnote">
            仅管理员账号可以进入。普通用户请使用客户端或 CLI。
          </Typography.Text>
        </Card>
      </section>
    </main>
  );
}
