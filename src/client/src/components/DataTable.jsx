import { useState } from "react";
import { Button, Input, Select, Space, Table } from "antd";
import { useData } from "../lib/data";
import RequestError from "./RequestError";

export default function DataTable({
  path,
  columns,
  actions,
  extraFilters,
  rowKey = "id",
  filter,
  sortFields = [],
  defaultSort = "id",
  defaultOrder = "asc",
  horizontalScroll = true,
}) {
  const [params, setParams] = useState({
    page: 1,
    page_size: 20,
    sort: defaultSort,
    order: defaultOrder,
  });
  const query = useData(path, { ...params, ...extraFilters });
  function change(key, value) {
    setParams((p) => ({ ...p, [key]: value, page: 1 }));
  }
  return (
    <Space direction="vertical" size="middle" style={{ width: "100%" }}>
      <div className="table-tools no-print">
        <Input.Search
          allowClear
          placeholder="Поиск по тексту или ID"
          onSearch={(value) => change("q", value)}
          style={{ width: 280 }}
        />
        {filter?.((key, value) => change(key, value))}
        {!!sortFields.length && (
          <Select
            aria-label="Поле сортировки"
            value={params.sort}
            onChange={(v) => change("sort", v)}
            options={sortFields}
            style={{ minWidth: 140 }}
          />
        )}
        <Select
          aria-label="Порядок сортировки"
          value={params.order}
          onChange={(v) => change("order", v)}
          options={[
            { value: "asc", label: "По возрастанию" },
            { value: "desc", label: "По убыванию" },
          ]}
          style={{ width: 180 }}
        />
        <Button onClick={() => query.refetch()} loading={query.isFetching}>
          Обновить
        </Button>
        {actions && <div className="table-tools-actions">{actions}</div>}
      </div>
      <RequestError error={query.error} retry={() => query.refetch()} />
      {!query.error && (
        <Table
          size="middle"
          columns={columns}
          dataSource={query.data?.data || []}
          rowKey={rowKey}
          loading={query.isFetching}
          scroll={horizontalScroll ? { x: "max-content" } : undefined}
          locale={{ emptyText: "Записей нет" }}
          pagination={{
            current: params.page,
            pageSize: params.page_size,
            total: query.data?.total || 0,
            showSizeChanger: true,
            pageSizeOptions: [10, 20, 50],
            showTotal: (total) => `Всего: ${total}`,
            onChange: (page, page_size) =>
              setParams((p) => ({
                ...p,
                page: page_size === p.page_size ? page : 1,
                page_size,
              })),
          }}
        />
      )}
    </Space>
  );
}
