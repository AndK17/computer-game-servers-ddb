import { useState } from "react";
import { Alert, Button, Card, Descriptions, Space } from "antd";
import { useSession } from "../context/DemoSessionContext";
import { formatDate, useData } from "../lib/data";
import PageHeader from "../components/PageHeader";
import DataTable from "../components/DataTable";
import EditDialog from "../components/EditDialog";
import RequestError from "../components/RequestError";
import { playerFields } from "../components/SessionForm";

export function PlayersPage() {
  const [editing, setEditing] = useState(undefined);
  return (
    <>
      <PageHeader title="Игроки" subtitle="Источник: центральные оригиналы" />
      <Card>
        <DataTable
          path="/players"
          columns={[
            { title: "ID", dataIndex: "id" },
            { title: "Ник", dataIndex: "nickname" },
            { title: "Email", dataIndex: "email" },
            { title: "Создан", dataIndex: "created_at", render: formatDate },
            {
              title: "Действия",
              fixed: "right",
              render: (_, row) => (
                <Button onClick={() => setEditing(row.id)}>Изменить</Button>
              ),
            },
          ]}
          sortFields={[
            { value: "id", label: "ID" },
            { value: "nickname", label: "Ник" },
            { value: "created_at", label: "Создание" },
          ]}
          actions={
            <Button type="primary" onClick={() => setEditing(null)}>
              Создать игрока
            </Button>
          }
        />
      </Card>
      {editing !== undefined && (
        <EditDialog
          title={editing == null ? "Создать игрока" : "Изменить игрока"}
          path="/players"
          recordId={editing}
          fields={playerFields}
          onClose={() => setEditing(undefined)}
        />
      )}
    </>
  );
}

export function ProfilePage() {
  const { session } = useSession();
  const [editing, setEditing] = useState(false);
  const [saved, setSaved] = useState(null);
  const query = useData("/players/me");
  const player = query.data?.data;
  const matches =
    saved &&
    player &&
    saved.nickname === player.nickname &&
    saved.email === player.email;
  return (
    <Space direction="vertical" size="middle" style={{ width: "100%" }}>
      <PageHeader
        title="Мой профиль"
        subtitle={`Источник просмотра: региональная копия · ${session.region_name}`}
      />
      {saved && (
        <Alert
          showIcon
          type="success"
          message="Изменения сохранены в ЦО"
          description={
            query.error
              ? "Повторное чтение региональной копии завершилось ошибкой"
              : matches
                ? "Поля этой записи совпадают с сохранёнными. Это не проверка всей репликации"
                : "Региональная копия пока отличается. Дождитесь доставки и обновите профиль"
          }
        />
      )}
      <RequestError error={query.error} retry={() => query.refetch()} />
      <Card loading={query.isPending}>
        {player && (
          <Descriptions
            column={1}
            items={[
              { key: "id", label: "ID", children: player.id },
              { key: "nickname", label: "Ник", children: player.nickname },
              { key: "email", label: "Email", children: player.email },
              {
                key: "created",
                label: "Создан",
                children: formatDate(player.created_at),
              },
            ]}
          />
        )}
      </Card>
      <Space>
        <Button type="primary" onClick={() => setEditing(true)}>
          Изменить оригинал в ЦО
        </Button>
        <Button onClick={() => query.refetch()} loading={query.isFetching}>
          Обновить региональную копию
        </Button>
      </Space>
      {editing && (
        <EditDialog
          title="Изменить собственный профиль в ЦО"
          path="/players"
          recordId="me"
          readPath="/players/me/source"
          fields={playerFields}
          onClose={() => setEditing(false)}
          onSaved={setSaved}
        />
      )}
    </Space>
  );
}
