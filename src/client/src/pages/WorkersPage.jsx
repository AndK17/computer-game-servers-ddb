import { workerStatus } from "../lib/labels";
import { sortOptions } from "../lib/labels";
import { useState } from "react";
import { Button, Card, Select, Space } from "antd";
import { regions, useSession } from "../context/DemoSessionContext";
import PageHeader from "../components/PageHeader";
import DataTable from "../components/DataTable";
import EditDialog from "../components/EditDialog";
import DictionarySelect from "../components/DictionarySelect";
import ConfirmAction from "../components/ConfirmAction";
import { workerFields } from "../features/entityFields";

export default function WorkersPage() {
  const { session } = useSession();
  const [editing, setEditing] = useState(undefined);
  const writable = session.role === "regional_admin";
  const path = writable ? `/regions/${session.region_id}/workers` : "/workers";
  return (
    <>
      <PageHeader
        title="Исполнители модерации"
        subtitle={`Источник: ${writable ? "региональный узел" : "сводная копия ЦО"}`}
      />
      <Card>
        <DataTable
        path={path}
        columns={[
          { title: "ID", dataIndex: "id" },
          { title: "Регион", dataIndex: "region_id" },
          { title: "Хост", dataIndex: "host" },
          { title: "Порт", dataIndex: "port" },
          { title: "Модель", dataIndex: "model_name" },
          { title: "Версия", dataIndex: "model_version" },
          { title: "Статус", dataIndex: "status_id", render: workerStatus },
          ...(writable
            ? [
                {
                  title: "Действия",
                  fixed: "right",
                  render: (_, row) => (
                    <Space>
                      <Button onClick={() => setEditing(row.id)}>
                        Изменить
                      </Button>
                      {row.status_id !== 2 && (
                        <ConfirmAction
                          label="Отключить"
                          path={`${path}/${row.id}`}
                          method="PATCH"
                          body={{ status_id: 2 }}
                          explanation="Исполнитель будет отключён. Назначенные жалобы перераспределят триггеры БД"
                        />
                      )}
                    </Space>
                  ),
                },
              ]
            : []),
        ]}
        sortFields={sortOptions([
          "id",
          "host",
          "model_name",
          "model_version",
          "status_id",
        ])}
        filter={(change) => (
          <>
            <div style={{ width: 220 }}>
              <DictionarySelect
                allowClear
                placeholder="Все статусы"
                path={
                  writable
                    ? `/regions/${session.region_id}/lookups/worker-statuses`
                    : "/lookups/worker-statuses"
                }
                onChange={(v) => change("status_id", v)}
              />
            </div>
            {!writable && (
              <Select
                allowClear
                placeholder="Все регионы"
                options={regions}
                onChange={(v) => change("region_id", v)}
                style={{ width: 180 }}
              />
            )}
          </>
        )}
        actions={
          writable && (
            <Button type="primary" onClick={() => setEditing(null)}>
              Создать исполнителя
            </Button>
          )
        }
        />
      </Card>
      {editing !== undefined && (
        <EditDialog
          title="Исполнитель"
          path={path}
          recordId={editing}
          fields={workerFields(session.region_id)}
          onClose={() => setEditing(undefined)}
        />
      )}
    </>
  );
}
