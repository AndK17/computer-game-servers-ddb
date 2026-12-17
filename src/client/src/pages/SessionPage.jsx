import { Alert, Card, Typography } from "antd";
import { useNavigate } from "react-router-dom";
import { useSession } from "../context/DemoSessionContext";
import SessionForm from "../components/SessionForm";

export default function SessionPage() {
  const { changeSession } = useSession();
  const navigate = useNavigate();
  async function selectSession(session) {
    await changeSession(session);
    navigate("/");
  }
  return (
    <main className="session-page">
      <Card className="session-card">
        <Typography.Text type="secondary">
          РАСПРЕДЕЛЁННАЯ БАЗА ДАННЫХ
        </Typography.Text>
        <Typography.Title level={1}>Игровая платформа</Typography.Title>
        <p>
          Выберите режим, чтобы просматривать данные и демонстрировать работу
          узлов PostgreSQL.
        </p>
        <Alert
          type="info"
          showIcon
          message="Это учебный выбор роли без пароля и проверки личности"
        />
        <SessionForm onSelected={selectSession} />
      </Card>
    </main>
  );
}
