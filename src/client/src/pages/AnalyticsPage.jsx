import { useState } from "react";
import { Button, Card, Select, Space, Statistic, Table } from "antd";
import { useSession } from "../context/DemoSessionContext";
import { formatDate, useData } from "../lib/data";
import { downloadCsv } from "../lib/csv";
import PageHeader from "../components/PageHeader";
import RegionPicker from "../components/RegionPicker";
import RequestError from "../components/RequestError";

const labels = {
  players: "Действующие игроки",
  workers: "Все исполнители",
  active_workers: "Активные исполнители",
  reports: "Все жалобы",
  open_reports: "Открытые жалобы",
  bans: "Действующие блокировки",
  matches: "Матчи",
};
const distributionColumns = [
  { title: "ID", dataIndex: "id" },
  { title: "Название", dataIndex: "name" },
  { title: "Количество", dataIndex: "count" },
];

const reportsByRole = {
  analyst: [
    {
      value: "leaderboard",
      label: "Общий рейтинг игроков",
      rowKey: "player_id",
      columns: [
        ["player_id", "Игрок"],
        ["total_score", "Сумма очков"],
      ],
    },
    {
      value: "regional-activity",
      label: "Активность регионов",
      rowKey: "region_id",
      columns: [
        ["region_id", "Регион"],
        ["matches_with_players", "Матчи с участниками"],
        ["players", "Уникальные игроки"],
        ["participations", "Участия"],
        ["average_score", "Средний балл за участие"],
      ],
    },
    {
      value: "report-reasons-by-region",
      label: "Причины жалоб по регионам",
      rowKey: (row) => `${row.region_id}:${row.reason_id}`,
      columns: [
        ["region_id", "Регион"],
        ["reason", "Причина"],
        ["reports_count", "Жалобы"],
      ],
    },
  ],
  central_admin: [
    {
      value: "moderation-decisions",
      label: "Решения модераторов",
      rowKey: (row) => `${row.region_id}:${row.worker_id}`,
      columns: [
        ["region_id", "Регион"],
        ["worker_id", "Исполнитель"],
        ["rejected", "Отклонено"],
        ["ban_decisions", "Решения о блокировке"],
        ["revoked_decisions", "Отменено"],
      ],
    },
    {
      value: "worker-workload",
      label: "Нагрузка исполнителей",
      rowKey: "worker_id",
      columns: [
        ["region_id", "Регион"],
        ["worker_id", "Исполнитель"],
        ["model_name", "Модель"],
        ["open_reports", "Открытые жалобы"],
      ],
    },
  ],
  regional_admin: [
    {
      value: "banned-participants",
      label: "Заблокированные участники матчей",
      rowKey: "player_id",
      columns: [
        ["player_id", "Игрок"],
        ["nickname", "Ник"],
        ["ban_reason", "Причина блокировки"],
        ["matches_played", "Матчи в регионе"],
      ],
    },
  ],
};

export default function AnalyticsPage() {
  const { session } = useSession();
  const [selected, setSelected] = useState("overview");
  const [node, setNode] = useState(
    session.role === "regional_admin" ? session.region_id : "central",
  );
  const reports = reportsByRole[session.role];
  const report = reports.find(({ value }) => value === selected);
  return (
    <>
      <PageHeader
        title="Отчёты"
        extra={
          <Select
            aria-label="Вид отчёта"
            value={selected}
            onChange={setSelected}
            options={[
              { value: "overview", label: "Отчёт выбранного узла" },
              ...reports.map(({ value, label }) => ({ value, label })),
            ]}
            style={{ minWidth: 290 }}
          />
        }
      />
      {report ? (
        <SummaryReport key={report.value} report={report} session={session} />
      ) : (
        <NodeReport node={node} setNode={setNode} />
      )}
    </>
  );
}

function SummaryReport({ report, session }) {
  const regional = session.role === "regional_admin";
  const path = regional
    ? `/regions/${session.region_id}/analytics/${report.value}`
    : `/analytics/${report.value}`;
  const query = useData(path);
  return (
    <Card>
      <p>
        Источник: {regional ? session.region_name || session.region_id : "ЦО"}
      </p>
      <div className="table-tools no-print">
        <Button onClick={() => query.refetch()} loading={query.isFetching}>
          Обновить
        </Button>
      </div>
      <RequestError error={query.error} retry={() => query.refetch()} />
      {!query.error && (
        <Table
          size="middle"
          rowKey={report.rowKey}
          columns={report.columns.map(([dataIndex, title]) => ({
            dataIndex,
            title,
            render: (value) => value ?? "—",
          }))}
          dataSource={query.data?.data || []}
          loading={query.isFetching}
          pagination={{ defaultPageSize: 20, hideOnSinglePage: true }}
          scroll={{ x: "max-content" }}
          locale={{ emptyText: "Записей нет" }}
        />
      )}
    </Card>
  );
}

function NodeReport({ node, setNode }) {
  const query = useData(
    node === "central" ? "/analytics" : `/regions/${node}/analytics`,
  );
  const data = query.data?.data;
  function exportCsv() {
    const rows = [
      ["Источник", data.source],
      ["Ответ получен", data.received_at],
      ["Показатель", "Значение"],
      ...Object.entries(data.counts).map(([key, value]) => [
        labels[key],
        value,
      ]),
      ["Жалобы по состояниям"],
      ["ID", "Название", "Количество"],
      ...data.by_status.map((r) => [r.id, r.name, r.count]),
      ["Жалобы по причинам"],
      ["ID", "Название", "Количество"],
      ...data.by_reason.map((r) => [r.id, r.name, r.count]),
      ...(data.top_players
        ? [
            ["Первые 20 игроков"],
            ["ID", "Ник", "Очки"],
            ...data.top_players.map((r) => [r.id, r.nickname, r.score]),
          ]
        : []),
    ];
    downloadCsv(rows, `report-${data.source}.csv`);
  }
  return (
    <>
      <Space wrap className="table-tools no-print">
        <RegionPicker central value={node} onChange={setNode} />
        <Button onClick={() => query.refetch()} loading={query.isFetching}>
          Обновить
        </Button>
        <Button disabled={!data || !!query.error} onClick={exportCsv}>
          Скачать CSV
        </Button>
        <Button
          disabled={!data || !!query.error}
          onClick={() => window.print()}
        >
          Печать
        </Button>
      </Space>
      <RequestError error={query.error} retry={() => query.refetch()} />
      {query.isPending && <Card loading />}
      {data && !query.error && (
        <>
          <p>
            Источник: {data.source.toUpperCase()} · Ответ получен:{" "}
            {formatDate(data.received_at)}
          </p>
          <p>Это время получения отчёта, а не последней консолидации.</p>
          {node === "central" && (
            <p>
              Число матчей включает все три региона и обновляется при чтении
              отчёта.
            </p>
          )}
          <div className="card-grid">
            {Object.entries(data.counts).map(([key, value]) => (
              <Card key={key}>
                <Statistic title={labels[key]} value={value} />
              </Card>
            ))}
          </div>
          <Space direction="vertical" size="middle" style={{ width: "100%" }}>
            <Card title="Жалобы по состояниям">
              <Table
                size="middle"
                rowKey="id"
                columns={distributionColumns}
                dataSource={data.by_status}
                pagination={false}
              />
            </Card>
            <Card title="Жалобы по причинам">
              <Table
                size="middle"
                rowKey="id"
                columns={distributionColumns}
                dataSource={data.by_reason}
                pagination={false}
              />
            </Card>
            {data.top_players && (
              <Card title="Первые 20 игроков по очкам">
                <Table
                  size="middle"
                  rowKey="id"
                  pagination={false}
                  dataSource={data.top_players}
                  columns={[
                    { title: "ID", dataIndex: "id" },
                    { title: "Ник", dataIndex: "nickname" },
                    { title: "Очки", dataIndex: "score" },
                  ]}
                />
              </Card>
            )}
          </Space>
        </>
      )}
    </>
  );
}
