import { useState } from "react";
import { Button, Card, Space, Statistic, Table, Typography } from "antd";
import { useSession } from "../context/DemoSessionContext";
import { formatDate, useData } from "../lib/data";
import { downloadCsv } from "../lib/csv";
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

export default function AnalyticsPage() {
  const { session } = useSession();
  const [node, setNode] = useState(
    session.role === "regional_admin" ? session.region_id : "central",
  );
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
      <Typography.Title>Отчёт выбранного узла</Typography.Title>
      <Space wrap className="no-print">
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
          <Typography.Title level={3}>Жалобы по состояниям</Typography.Title>
          <Table
            rowKey="id"
            columns={distributionColumns}
            dataSource={data.by_status}
            pagination={false}
          />
          <Typography.Title level={3}>Жалобы по причинам</Typography.Title>
          <Table
            rowKey="id"
            columns={distributionColumns}
            dataSource={data.by_reason}
            pagination={false}
          />
          {data.top_players && (
            <>
              <Typography.Title level={3}>
                Первые 20 игроков по очкам
              </Typography.Title>
              <Table
                rowKey="id"
                pagination={false}
                dataSource={data.top_players}
                columns={[
                  { title: "ID", dataIndex: "id" },
                  { title: "Ник", dataIndex: "nickname" },
                  { title: "Очки", dataIndex: "score" },
                ]}
              />
            </>
          )}
        </>
      )}
    </>
  );
}
