import { Button, Result } from "antd";
import { useNavigate } from "react-router-dom";

export function NotFoundPage() {
  const navigate = useNavigate();
  return (
    <div className="full-screen-center">
      <Result
        status="404"
        title="页面不存在"
        subTitle="链接可能已经失效，或者你没有访问该页面的权限。"
        extra={
          <Button type="primary" onClick={() => navigate("/admin")}>
            返回管理后台
          </Button>
        }
      />
    </div>
  );
}
