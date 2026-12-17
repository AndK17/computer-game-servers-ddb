import { matchStatus } from "../lib/labels";
import { useState } from "react";
import { Alert, Button, Card, Table } from "antd";
import { Link } from "react-router-dom";
import { formatDate, useData } from "../lib/data";
import { useSession } from "../context/DemoSessionContext";
import PageHeader from "../components/PageHeader";
import RequestError from "../components/RequestError";
import { statColumns } from "./MatchPage";

export default function HistoryPage() {
  const { session } = useSession();
  const [page, setPage] = useState({ page: 1, page_size: 20 });
  const query = useData("/players/me/history", page);
  const unavailable = query.data?.unavailable_regions || [];
  return (
    <>
      <PageHeader
        title="Моя история"
        subtitle={`Функция player_history · узел подключения: ${session.region_name}`}
        extra={
          <Button onClick={() => query.refetch()} loading={query.isFetching}>
            Обновить
          </Button>
        }
      />
      <RequestError error={query.error} retry={() => query.refetch()} />
      {!!unavailable.length && (
        <Alert
          showIcon
          type="warning"
          message={`История неполная. Недоступные регионы: ${unavailable.join(", ")}`}
          description="Показаны только доступные записи. Пустая таблица не означает отсутствие матчей во всей системе"
        />
      )}
      {!query.error && (
        <Card>
          <Table
            size="middle"
            rowKey="id"
          loading={query.isFetching}
          dataSource={query.data?.data || []}
          scroll={{ x: "max-content" }}
          locale={{
            emptyText: unavailable.length
              ? "Нет записей в доступных регионах"
              : "Матчей нет",
          }}
          columns={[
            { title: "Регион", dataIndex: "region_id" },
            {
              title: "Матч",
              dataIndex: "match_id",
              render: (id, row) => (
                <Link to={`/matches/${row.region_id}/${id}`}>{id}</Link>
              ),
            },
            { title: "Начало", dataIndex: "started_at", render: formatDate },
            {
              title: "Состояние",
              dataIndex: "match_status_id",
              render: matchStatus,
            },
            ...statColumns,
          ]}
          pagination={{
            current: page.page,
            pageSize: page.page_size,
            total: query.data?.total || 0,
            showSizeChanger: true,
            pageSizeOptions: [10, 20, 50],
            onChange: (number, size) =>
              setPage({
                page: size === page.page_size ? number : 1,
                page_size: size,
              }),
          }}
          />
        </Card>
      )}
    </>
  );
}
