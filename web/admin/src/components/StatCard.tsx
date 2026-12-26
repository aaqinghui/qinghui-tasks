import type { ReactNode } from "react";
import { Card, Typography } from "antd";

export function StatCard({
  label,
  value,
  hint,
  icon,
  tone = "blue"
}: {
  label: string;
  value: ReactNode;
  hint?: ReactNode;
  icon?: ReactNode;
  tone?: "blue" | "green" | "amber" | "red" | "violet";
}) {
  return (
    <Card className={`stat-card stat-card-${tone}`} bordered={false}>
      <div className="stat-card-top">
        <Typography.Text className="stat-label">{label}</Typography.Text>
        {icon && <span className="stat-icon">{icon}</span>}
      </div>
      <div className="stat-value">{value}</div>
      {hint && <div className="stat-hint">{hint}</div>}
    </Card>
  );
}
