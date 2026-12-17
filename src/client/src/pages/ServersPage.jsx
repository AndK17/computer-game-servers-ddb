import { serverStatus } from "../lib/labels";
import { useState } from "react";
import { Button, Card, Space } from "antd";
import { useSession } from "../context/DemoSessionContext";
import PageHeader from "../components/PageHeader";
import RegionPicker from "../components/RegionPicker";
import DataTable from "../components/DataTable";
import EditDialog from "../components/EditDialog";
import ConfirmAction from "../components/ConfirmAction";
import DictionarySelect from "../components/DictionarySelect";
import { serverFields } from "../features/entityFields";

export default function ServersPage() {
  const { session } = useSession();
  const [region, setRegion] = useState(session.region_id || 1);
  const [editing, setEditing] = useState(undefined);
  const path = `/regions/${region}/servers`;
  const writable = session.role === "regional_admin";
  return (
    <>
      <PageHeader
        title="Серверы"
        subtitle="Источник: региональный узел"
        extra={<RegionPicker value={region} onChange={setRegion} />}
      />
      <Card>
        <DataTable
          key={path}
          path={path}
          columns={[
            { title: "ID", dataIndex: "id" },
            { title: "Регион", dataIndex: "region_id" },
            { title: "Название", dataIndex: "name" },
            { title: "Хост", dataIndex: "host" },
            { title: "Порт", dataIndex: "port" },
            { title: "Статус", dataIndex: "status_id", render: serverStatus },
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
                      <ConfirmAction
                        label="Удалить"
                        path={`${path}/${row.id}`}
                        method="DELETE"
                        danger
                        explanation="Удаление сервера. Если с ним связаны матчи, БД отклонит операцию"
                      />
                    </Space>
                  ),
                },
              ]
            : []),
        ]}
        sortFields={["id", "name", "host", "port", "status_id"].map(
          (value) => ({
            value,
            label: {
              id: "ID",
              name: "Название",
              host: "Хост",
              port: "Порт",
              status_id: "Статус",
            }[value],
          }),
        )}
        filter={(change) => (
          <div style={{ width: 220 }}>
            <DictionarySelect
              placeholder="Все статусы"
              allowClear
              path={`/regions/${region}/lookups/server-statuses`}
              onChange={(v) => change("status_id", v)}
            />
          </div>
        )}
        actions={
          writable && (
            <Button type="primary" onClick={() => setEditing(null)}>
              Создать сервер
            </Button>
          )
        }
        />
      </Card>
      {editing !== undefined && (
        <EditDialog
          title="Сервер"
          path={path}
          recordId={editing}
          fields={serverFields(region)}
          onClose={() => setEditing(undefined)}
        />
      )}
    </>
  );
}
