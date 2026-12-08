import SessionSwitcher from "./SessionSwitcher";
import { Layout, Menu, Space, Tag, Typography } from "antd";
import { Link, Outlet, useLocation } from "react-router-dom";
import { roles, useSession } from "../context/DemoSessionContext";

export default function AppLayout() {
  const { session } = useSession();
  const location = useLocation();
  const items = [
    ["/", "Обзор", true],
    ["/servers", "Серверы", true],
    ["/matches", "Матчи", true],
    ["/players", "Игроки", session.role === "central_admin"],
    ["/profile", "Мой профиль", session.role === "player"],
    ["/history", "Моя история", session.role === "player"],
    ["/workers", "Исполнители", session.role !== "player"],
    ["/reports", "Жалобы", true],
    ["/bans", "Блокировки", true],
    ["/catalog", "Справочники", session.role !== "player"],
    [
      "/demo",
      "Демонстрация",
      ["regional_admin", "central_admin"].includes(session.role),
    ],
    ["/analytics", "Отчёты", session.role !== "player"],
  ]
    .filter((item) => item[2])
    .map(([key, title]) => ({ key, label: <Link to={key}>{title}</Link> }));
  return (
    <Layout className="app-layout">
      <Layout.Sider breakpoint="lg" collapsedWidth="0" className="no-print">
        <div className="brand">
          GAME / DB<span>Распределённая платформа</span>
        </div>
        <Menu
          theme="dark"
          selectedKeys={[`/${location.pathname.split("/")[1]}`]}
          items={items}
        />
      </Layout.Sider>
      <Layout>
        <Layout.Header className="app-header no-print">
          <Space wrap>
            <Tag color="blue">{roles[session.role]}</Tag>
            {session.region_id && (
              <Tag>{session.region_name || `Регион ${session.region_id}`}</Tag>
            )}
            {session.player_id && (
              <Tag>
                {session.nickname} · {session.player_id}
              </Tag>
            )}
          </Space>
          <SessionSwitcher />
        </Layout.Header>
        <Layout.Content className="app-content">
          <Outlet />
        </Layout.Content>
        <Layout.Footer className="no-print">
          <Typography.Text type="secondary">
            Учебная демонстрация · выбор роли не подтверждает личность
          </Typography.Text>
        </Layout.Footer>
      </Layout>
    </Layout>
  );
}
