import { useState } from "react";
import { Button, Card, Space, Alert } from "antd";
import { Link } from "react-router-dom";
import { roles, useSession } from "../context/DemoSessionContext";
import { request } from "../api/client";
import PageHeader from "../components/PageHeader";
import RequestError from "../components/RequestError";

export default function OverviewPage() {
  const { session } = useSession();
  const [checks, setChecks] = useState({});
  const [busy, setBusy] = useState(null);
  const nodes =
    session.role === "regional_admin"
      ? [[null, "eu", "as", "us"][session.region_id]]
      : ["central", "eu", "as", "us"];
  async function check(node) {
    setBusy(node);
    try {
      const result = await request(`/health/nodes/${node}`, { session });
      setChecks((v) => ({ ...v, [node]: result.data }));
    } catch (error) {
      setChecks((v) => ({ ...v, [node]: { error } }));
    } finally {
      setBusy(null);
    }
  }
  return (
    <Space direction="vertical" size="large" style={{ width: "100%" }}>
      <PageHeader
        title="Обзор"
        subtitle={`${roles[session.role]} · ${session.region_name || "Центральные и региональные данные"}`}
      />
      <Alert
        type="info"
        showIcon
        closable
        message="Данные читаются с выбранного узла"
        description="Обновление таблицы повторяет чтение. Репликация, консолидация и обновление снимков — отдельные процессы."
      />
      <div className="card-grid">
        <Card title="Игровые данные">
          <p>Серверы, матчи и статистика участников по регионам.</p>
          <Space>
            <Link to="/servers">Серверы</Link>
            <Link to="/matches">Матчи</Link>
          </Space>
        </Card>
        <Card title="Модерация">
          <p>Региональные решения, центральные баны и их региональные копии.</p>
          <Space>
            <Link to="/reports">Жалобы</Link>
            <Link to="/bans">Блокировки</Link>
          </Space>
        </Card>
      </div>
      {session.role !== "player" && (
        <Card title="Доступность узлов">
          <Space direction="vertical" style={{ width: "100%" }}>
            {nodes.map((node) => (
              <div key={node}>
                <Button
                  loading={busy === node}
                  disabled={busy !== null}
                  onClick={() => check(node)}
                >
                  Проверить {node.toUpperCase()}
                </Button>
                {checks[node]?.status && (
                  <span>
                    {" "}
                    Доступен ·{" "}
                    {new Date(checks[node].checked_at).toLocaleString("ru-RU")}
                  </span>
                )}
                <RequestError error={checks[node]?.error} />
              </div>
            ))}
          </Space>
        </Card>
      )}
    </Space>
  );
}
