import { sortOptions } from "../lib/labels";
import { useState } from "react";
import {
  Alert,
  Button,
  Card,
  Descriptions,
  Dropdown,
  Form,
  Input,
  InputNumber,
  Modal,
  Select,
  Space,
  Spin,
  Tag,
} from "antd";
import { Link, useParams } from "react-router-dom";
import { useSession, regions } from "../context/DemoSessionContext";
import { formatDate, useData } from "../lib/data";
import PageHeader from "../components/PageHeader";
import DataTable from "../components/DataTable";
import EditDialog from "../components/EditDialog";
import { ConfirmActionDialog } from "../components/ConfirmAction";
import DictionarySelect from "../components/DictionarySelect";
import RequestError from "../components/RequestError";
import { reportStatuses, statusLabel } from "../features/reportStatus";

export function ReportDetails({ path, listItem }) {
  const query = useData(path);
  const row = query.data?.data;
  const reasonName =
    listItem?.reason_id === row?.reason_id ? listItem?.reason_name : undefined;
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
            {
              key: "reason",
              label: "Причина",
              children: reasonName
                ? `${reasonName} (${row.reason_id})`
                : row.reason_id,
            },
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
      <PageHeader
        back={<Link to="/reports">← Жалобы</Link>}
        title={`Жалоба ${reportId}`}
      />
      <Card>
        <ReportDetails path={path} />
      </Card>
    </>
  );
}

function ReportActionsMenu({ row, path, canModerate, onSelect }) {
  if (![1, 2].includes(row.status_id)) return null;

  const reportPath = `${path}/${row.id}`;
  const actions = [
    {
      value: "delete",
      label: "Удалить",
      path: reportPath,
      method: "DELETE",
      danger: true,
    },
  ];
  if (canModerate && row.worker_id) {
    const decisions =
      row.status_id === 1
        ? [{ value: "start", label: "Начать рассмотрение" }]
        : [
            { value: "reject", label: "Отклонить" },
            {
              value: "ban",
              label: "Решение о блокировке",
              danger: true,
              explanation:
                "Сохранить региональное решение о блокировке? Центральный бан появится после консолидации",
            },
          ];
    actions.push(
      ...decisions.map((decision) => ({
        ...decision,
        path: `${reportPath}/decision`,
        body: { worker_id: row.worker_id, action: decision.value },
      })),
    );
  }

  return (
    <Dropdown
      autoFocus
      trigger={["click"]}
      menu={{
        items: actions.map(({ value, ...action }) => ({
          key: value,
          label: action.label,
          danger: action.danger,
          onClick: () => onSelect(action),
        })),
      }}
    >
      <Button
        className="no-print"
        type="text"
        size="small"
        aria-label={`Действия по жалобе ${row.id}`}
        aria-haspopup="menu"
      >
        ⋯
      </Button>
    </Dropdown>
  );
}

export default function ReportsPage() {
  const { session } = useSession();
  const [editing, setEditing] = useState(undefined);
  const [detail, setDetail] = useState(null);
  const [pendingAction, setPendingAction] = useState(null);
  const central = ["central_admin", "analyst"].includes(session.role);
  const path = central ? "/reports" : `/regions/${session.region_id}/reports`;
  return (
    <Space direction="vertical" size="middle" style={{ width: "100%" }}>
      <PageHeader
        title="Жалобы"
        subtitle={`Источник: ${central ? "сводная копия ЦО без локальных матчей" : "региональный узел"}`}
      />
      <Alert
        showIcon
        closable
        type="info"
        message="Решение о блокировке не означает наличие действующего бана"
        description="Центральный бан создаётся триггером после консолидации, затем доставляется в регионы"
      />
      {session.role === "player" && (
        <p style={{ margin: 0 }}>
          Чтобы подать жалобу, откройте <Link to="/matches">матч</Link> и
          выберите другого участника.
        </p>
      )}
      <Card className="reports-table">
        <DataTable
          path={path}
          horizontalScroll={false}
          defaultSort={central ? "created_at" : "id"}
          defaultOrder={central ? "desc" : "asc"}
          columns={[
            {
              title: "ID",
              dataIndex: "id",
              render: (id, row) => (
                <Space wrap size={4}>
                  <Button
                    className="report-id"
                    type="link"
                    size="small"
                    onClick={() => setDetail(row)}
                  >
                    {id}
                  </Button>
                  {!central && (
                    <ReportActionsMenu
                      row={row}
                      path={path}
                      canModerate={session.role === "regional_admin"}
                      onSelect={(action) =>
                        setPendingAction({ ...action, open: true })
                      }
                    />
                  )}
                </Space>
              ),
            },
            { title: "Регион", dataIndex: "region_id", responsive: ["lg"] },
            { title: "Автор", dataIndex: "reporter_id", responsive: ["lg"] },
            {
              title: "Обвиняемый",
              dataIndex: "reported_player_id",
              responsive: ["lg"],
            },
            ...(central
              ? [
                  {
                    title: "Причина",
                    dataIndex: "reason_name",
                    responsive: ["lg"],
                  },
                ]
              : []),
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
              responsive: ["lg"],
              render: (id) => id ?? "Не назначен",
            },
            { title: "Создана", dataIndex: "created_at", render: formatDate },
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
      </Card>
      {detail && (
        <Modal
          open
          title="Жалоба"
          onCancel={() => setDetail(null)}
          footer={<Button onClick={() => setDetail(null)}>Закрыть</Button>}
        >
          <ReportDetails path={`${path}/${detail.id}`} listItem={detail} />
        </Modal>
      )}
      {pendingAction && (
        <ConfirmActionDialog
          {...pendingAction}
          onClose={() =>
            setPendingAction((action) => ({ ...action, open: false }))
          }
        />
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
    </Space>
  );
}
