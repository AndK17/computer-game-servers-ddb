import { sortOptions } from "../lib/labels";
import { useState } from "react";
import {
  Alert,
  Button,
  Descriptions,
  Form,
  Input,
  InputNumber,
  Modal,
  Select,
  Space,
  Spin,
  Tag,
  Typography,
} from "antd";
import { Link, useParams } from "react-router-dom";
import { useSession, regions } from "../context/DemoSessionContext";
import { formatDate, useData } from "../lib/data";
import DataTable from "../components/DataTable";
import EditDialog from "../components/EditDialog";
import ConfirmAction from "../components/ConfirmAction";
import DictionarySelect from "../components/DictionarySelect";
import RequestError from "../components/RequestError";
import { reportStatuses, statusLabel } from "../features/reportStatus";

export function ReportDetails({ path }) {
  const query = useData(path);
  const row = query.data?.data;
  return (
    <>
      <RequestError error={query.error} retry={() => query.refetch()} />
      {query.isPending && <Spin />}
      {row && (
        <Descriptions
          column={1}
          items={[
            { key: "id", label: "ID", children: row.id },
            { key: "region", label: "Регион", children: row.region_id },
            ...(row.match_id
              ? [
                  {
                    key: "match",
                    label: "Матч",
                    children: (
                      <Link to={`/matches/${row.region_id}/${row.match_id}`}>
                        {row.match_id}
                      </Link>
                    ),
                  },
                ]
              : []),
            { key: "reporter", label: "Автор", children: row.reporter_id },
            {
              key: "reported",
              label: "Обвиняемый",
              children: row.reported_player_id,
            },
            {
              key: "status",
              label: "Состояние",
              children: statusLabel(row.status_id),
            },
            {
              key: "worker",
              label: "Исполнитель",
              children: row.worker_id ?? "Не назначен",
            },
            { key: "reason", label: "Причина", children: row.reason_id },
            {
              key: "created",
              label: "Создана",
              children: formatDate(row.created_at),
            },
            {
              key: "resolved",
              label: "Решение",
              children: formatDate(row.resolved_at),
            },
            {
              key: "comment",
              label: "Комментарий",
              children: (
                <span
                  style={{ whiteSpace: "pre-wrap", overflowWrap: "anywhere" }}
                >
                  {row.comment}
                </span>
              ),
            },
          ]}
        />
      )}
    </>
  );
}

export function ReportPage() {
  const { reportId } = useParams();
  const { session } = useSession();
  const path = ["central_admin", "analyst"].includes(session.role)
    ? `/reports/${reportId}`
    : `/regions/${session.region_id}/reports/${reportId}`;
  return (
    <>
      <Link to="/reports">← Жалобы</Link>
      <Typography.Title level={2}>Жалоба {reportId}</Typography.Title>
      <ReportDetails path={path} />
    </>
  );
}

export default function ReportsPage() {
  const { session } = useSession();
  const [editing, setEditing] = useState(undefined);
  const [detail, setDetail] = useState(null);
  const central = ["central_admin", "analyst"].includes(session.role);
  const path = central ? "/reports" : `/regions/${session.region_id}/reports`;
  return (
    <>
      <Typography.Title>Жалобы</Typography.Title>
      <p>
        Источник:{" "}
        {central
          ? "сводная копия ЦО без локальных матчей"
          : "региональный узел"}
      </p>
      <Alert
        showIcon
        type="info"
        message="Решение о блокировке не означает наличие действующего бана"
        description="Центральный бан создаётся триггером после консолидации, затем доставляется в регионы"
      />
      {session.role === "player" && (
        <p>
          Чтобы подать жалобу, откройте <Link to="/matches">матч</Link> и
          выберите другого участника.
        </p>
      )}
      <DataTable
        path={path}
        defaultSort={central ? "created_at" : "id"}
        defaultOrder={central ? "desc" : "asc"}
        columns={[
          {
            title: "ID",
            dataIndex: "id",
            render: (id) => (
              <Button type="link" onClick={() => setDetail(id)}>
                {id}
              </Button>
            ),
          },
          { title: "Регион", dataIndex: "region_id" },
          { title: "Автор", dataIndex: "reporter_id" },
          { title: "Обвиняемый", dataIndex: "reported_player_id" },
          ...(central ? [{ title: "Причина", dataIndex: "reason_name" }] : []),
          {
            title: "Состояние",
            dataIndex: "status_id",
            render: (id) => (
              <Tag color={id === 4 ? "orange" : "default"}>
                {statusLabel(id)}
              </Tag>
            ),
          },
          {
            title: "Исполнитель",
            dataIndex: "worker_id",
            render: (id) => id ?? "Не назначен",
          },
          {
            title: "Комментарий",
            dataIndex: "comment",
            ellipsis: true,
            width: 220,
          },
          { title: "Создана", dataIndex: "created_at", render: formatDate },
          ...(!central
            ? [
                {
                  title: "Действия",
                  render: (_, row) =>
                    [1, 2].includes(row.status_id) && (
                      <Space wrap>
                        <Button onClick={() => setEditing(row.id)}>
                          Изменить
                        </Button>
                        <ConfirmAction
                          label="Удалить"
                          method="DELETE"
                          path={`${path}/${row.id}`}
                          danger
                        />
                        {session.role === "regional_admin" &&
                          row.worker_id &&
                          (row.status_id === 1 ? (
                            <ConfirmAction
                              label="Начать рассмотрение"
                              path={`${path}/${row.id}/decision`}
                              body={{
                                worker_id: row.worker_id,
                                action: "start",
                              }}
                            />
                          ) : (
                            <>
                              <ConfirmAction
                                label="Отклонить"
                                path={`${path}/${row.id}/decision`}
                                body={{
                                  worker_id: row.worker_id,
                                  action: "reject",
                                }}
                              />
                              <ConfirmAction
                                label="Решение о блокировке"
                                path={`${path}/${row.id}/decision`}
                                body={{
                                  worker_id: row.worker_id,
                                  action: "ban",
                                }}
                                danger
                                explanation="Сохранить региональное решение о блокировке? Центральный бан появится после консолидации"
                              />
                            </>
                          ))}
                      </Space>
                    ),
                },
              ]
            : []),
        ]}
        sortFields={sortOptions([
          "id",
          "created_at",
          "status_id",
          "reported_player_id",
        ])}
        filter={(change) => (
          <>
            <Select
              allowClear
              placeholder="Все состояния"
              options={reportStatuses}
              onChange={(v) => change("status_id", v)}
              style={{ width: 240 }}
            />
            {central && (
              <>
                <Select
                  allowClear
                  placeholder="Все регионы"
                  options={regions}
                  onChange={(v) => change("region_id", v)}
                  style={{ width: 180 }}
                />
                <InputNumber
                  aria-label="ID обвиняемого"
                  placeholder="ID обвиняемого"
                  min={1}
                  max={2147483647}
                  precision={0}
                  controls={false}
                  onChange={(id) =>
                    change(
                      "reported_player_id",
                      Number.isInteger(id) && id >= 1 && id <= 2147483647
                        ? id
                        : undefined,
                    )
                  }
                  style={{ width: 160 }}
                />
              </>
            )}
          </>
        )}
      />
      {detail && (
        <Modal
          open
          title="Жалоба"
          onCancel={() => setDetail(null)}
          footer={<Button onClick={() => setDetail(null)}>Закрыть</Button>}
        >
          <ReportDetails path={`${path}/${detail}`} />
        </Modal>
      )}
      {editing !== undefined && (
        <EditDialog
          title="Изменить открытую жалобу"
          path={path}
          recordId={editing}
          onClose={() => setEditing(undefined)}
          fields={
            <>
              <Form.Item
                name="reason_id"
                label="Причина"
                rules={[{ required: true }]}
              >
                <DictionarySelect
                  path={`/regions/${session.region_id}/lookups/report-reasons`}
                />
              </Form.Item>
              <Form.Item
                name="comment"
                label="Комментарий"
                rules={[{ required: true, max: 10000 }]}
              >
                <Input.TextArea rows={5} maxLength={10000} />
              </Form.Item>
            </>
          }
        />
      )}
    </>
  );
}
