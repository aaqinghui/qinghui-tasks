import { useMutation } from "@tanstack/react-query";
import { CheckCircleFilled, SafetyCertificateOutlined } from "@ant-design/icons";
import { Alert, Button, Card, Form, Input, Typography } from "antd";
import { useState } from "react";
import { useSearchParams } from "react-router-dom";
import { approveDevice } from "../api/client";

type DeviceValues = { userCode: string; email: string; password: string };

export function DevicePage() {
  const [params] = useSearchParams();
  const initialCode = params.get("code") ?? "";
  const [approvedEmail, setApprovedEmail] = useState("");
  const mutation = useMutation({
    mutationFn: (values: DeviceValues) =>
      approveDevice(values.userCode, values.email, values.password),
    onSuccess: (response) => setApprovedEmail(response.user.email)
  });

  return (
    <main className="device-page">
      <div className="device-backdrop" />
      <Card className="device-card" bordered={false}>
        <div className="device-mark">
          <div className="brand-mark large">清</div>
        </div>
        {mutation.isSuccess ? (
          <div className="device-success">
            <CheckCircleFilled />
            <Typography.Title level={2}>设备已授权</Typography.Title>
            <Typography.Paragraph type="secondary">
              已为 {approvedEmail} 登录清辉 CLI。可以关闭此页面，回到飞书继续操作。
            </Typography.Paragraph>
          </div>
        ) : (
          <>
            <div className="device-heading">
              <span className="eyebrow">CLI DEVICE AUTHORIZATION</span>
              <Typography.Title level={2}>登录一台设备</Typography.Title>
              <Typography.Paragraph type="secondary">
                使用你的清辉清单账号登录。登录成功即授权发起请求的 CLI 设备，不需要额外确认。
              </Typography.Paragraph>
            </div>
            {mutation.error && (
              <Alert
                type="error"
                showIcon
                className="device-error"
                message="授权失败"
                description={mutation.error.message}
              />
            )}
            <Form<DeviceValues>
              layout="vertical"
              requiredMark={false}
              initialValues={{ userCode: initialCode }}
              onFinish={(values) => mutation.mutate(values)}
            >
              <Form.Item label="设备确认码" name="userCode" rules={[{ required: true, message: "请输入确认码" }]}>
                <Input size="large" placeholder="ABCD-EFGH" maxLength={9} className="code-input" />
              </Form.Item>
              <Form.Item label="邮箱" name="email" rules={[{ required: true, message: "请输入邮箱" }, { type: "email", message: "邮箱格式不正确" }]}>
                <Input size="large" placeholder="owner@example.com" autoComplete="email" />
              </Form.Item>
              <Form.Item label="密码" name="password" rules={[{ required: true, message: "请输入密码" }]}>
                <Input.Password size="large" placeholder="账号密码" autoComplete="current-password" />
              </Form.Item>
              <Button
                type="primary"
                htmlType="submit"
                block
                size="large"
                loading={mutation.isPending}
                icon={<SafetyCertificateOutlined />}
              >
                登录并授权设备
              </Button>
            </Form>
            <Typography.Text type="secondary" className="device-footnote">
              只支持本实例已有账号。CLI 会轮询登录结果并自动保存会话。
            </Typography.Text>
          </>
        )}
      </Card>
    </main>
  );
}
