import { Typography } from "antd";

export default function PageHeader({ title, subtitle, extra, back }) {
  return (
    <div className="page-header">
      <div className="page-header-main">
        {back && (
          <div className="no-print" style={{ marginBottom: 6 }}>
            {back}
          </div>
        )}
        <Typography.Title level={2} className="page-header-title">
          {title}
        </Typography.Title>
        {subtitle && <div className="page-header-subtitle">{subtitle}</div>}
      </div>
      {extra && <div className="page-header-extra no-print">{extra}</div>}
    </div>
  );
}
