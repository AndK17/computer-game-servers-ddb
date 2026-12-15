import { sortOptions, matchResult, matchStatus } from "../lib/labels";
import { useState } from "react";
import {
  Alert,
  Button,
  Card,
  Descriptions,
  Form,
  Input,
  Space,
} from "antd";
import { Link, useParams } from "react-router-dom";
import { useSession } from "../context/DemoSessionContext";
import { formatDate, useData } from "../lib/data";
import PageHeader from "../components/PageHeader";
import DataTable from "../components/DataTable";
import EditDialog from "../components/EditDialog";
import ConfirmAction from "../components/ConfirmAction";
import DictionarySelect from "../components/DictionarySelect";
import RequestError from "../components/RequestError";
import { statsFields } from "../features/matchFields";

export const statColumns = [
  { title: "Игрок", dataIndex: "player_id" },
  { title: "Результат", dataIndex: "result_id", render: matchResult },
  { title: "Убийства", dataIndex: "kills" },
  { title: "Смерти", dataIndex: "deaths" },
  { title: "Помощь", dataIndex: "assists" },
  { title: "Очки", dataIndex: "score" },
];

export default function MatchPage() {
  const { region, matchId } = useParams();
  const { session } = useSession();
  const [editing, setEditing] = useState(undefined);
  const [reported, setReported] = useState(null);
  const [submitted, setSubmitted] = useState(false);
  const path = `/regions/${region}/matches/${matchId}`;
  const query = useData(path);
  const writable =
    session.role === "regional_admin" && String(session.region_id) === region;
  const canReport =
    session.role === "player" && String(session.region_id) === region;
  const match = query.data?.data;
  return (
    <Space direction="vertical" size="middle" style={{ width: "100%" }}>
      <PageHeader
        back={<Link to="/matches">← Матчи</Link>}
        title={`Матч ${matchId}`}
        subtitle={`Источник: регион ${region}`}
      />
      <RequestError error={query.error} retry={() => query.refetch()} />
      <Card loading={query.isPending}>
        {match && (
          <Descriptions
            items={[
              { key: "server", label: "Сервер", children: match.server_id },
              {
                key: "status",
                label: "Состояние",
                children: matchStatus(match.status_id),
              },
              {
                key: "start",
                label: "Начало",
                children: formatDate(match.started_at),
              },
              {
                key: "end",
                label: "Завершение",
                children: formatDate(match.finished_at),
              },
            ]}
          />
        )}
      </Card>
      <Card title="Участники">
        {submitted && (
          <Alert type="success" showIcon message="Жалоба сохранена" />
        )}
        {canReport && (
          <p>
            Подать жалобу можно только на другого участника своего матча. Участие
            обоих игроков проверяется при сохранении.
          </p>
        )}
        <DataTable
          path={`${path}/participants`}
          columns={[
            { title: "ID участия", dataIndex: "id" },
            ...statColumns,
            {
              title: "Действия",
              fixed: "right",
              render: (_, row) => (
              <Space>
                {writable && (
                  <>
                    <Button onClick={() => setEditing(row.id)}>Изменить</Button>
                    <ConfirmAction
                      label="Удалить"
                      method="DELETE"
                      path={`${path}/participants/${row.id}`}
                      danger
                    />
                  </>
                )}
                {canReport && row.player_id !== session.player_id && (
                  <Button onClick={() => setReported(row.player_id)}>
                    Подать жалобу
                  </Button>
                )}
              </Space>
            ),
          },
        ]}
        sortFields={sortOptions(["id", "player_id", "score", "kills"])}
        actions={
          writable && (
            <Button type="primary" onClick={() => setEditing(null)}>
              Добавить участника
            </Button>
          )
        }
        />
      </Card>
      {editing !== undefined && (
        <EditDialog
          title="Участник матча"
          path={`${path}/participants`}
          recordId={editing}
          fields={statsFields(region, editing != null)}
          onClose={() => setEditing(undefined)}
        />
      )}
      {reported != null && (
        <EditDialog
          title={`Жалоба на игрока ${reported}`}
          path={`/regions/${region}/reports`}
          fields={
            <>
              <Form.Item
                name="reason_id"
                label="Причина"
                rules={[{ required: true }]}
              >
                <DictionarySelect
                  path={`/regions/${region}/lookups/report-reasons`}
                />
              </Form.Item>
              <Form.Item
                name="comment"
                label="Комментарий"
                rules={[{ required: true, max: 10000 }]}
              >
                <Input.TextArea rows={4} maxLength={10000} />
              </Form.Item>
            </>
          }
          transform={(values) => ({
            ...values,
            match_id: matchId,
            reported_player_id: reported,
          })}
          onSaved={() => setSubmitted(true)}
          onClose={() => setReported(null)}
        />
      )}
    </Space>
  );
}
