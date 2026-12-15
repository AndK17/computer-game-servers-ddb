import SimulationForm from "../features/SimulationForm";
import { matchStatus } from "../lib/labels";
import { sortOptions } from "../lib/labels";
import { useState } from "react";
import { Button, Card, Modal, Space } from "antd";
import { Link } from "react-router-dom";
import { useSession } from "../context/DemoSessionContext";
import { formatDate } from "../lib/data";
import PageHeader from "../components/PageHeader";
import RegionPicker from "../components/RegionPicker";
import DataTable from "../components/DataTable";
import EditDialog from "../components/EditDialog";
import ConfirmAction from "../components/ConfirmAction";
import DictionarySelect from "../components/DictionarySelect";
import {
  matchFields,
  prepareMatch,
  transformMatch,
} from "../features/matchFields";

export default function MatchesPage() {
  const { session } = useSession();
  const [region, setRegion] = useState(session.region_id || 1);
  const [simulating, setSimulating] = useState(false);
  const [simulationBusy, setSimulationBusy] = useState(false);
  const [editing, setEditing] = useState(undefined);
  const path = `/regions/${region}/matches`;
  const writable = session.role === "regional_admin";
  return (
    <>
      <PageHeader
        title="Матчи"
        subtitle="Источник: региональный узел"
        extra={<RegionPicker value={region} onChange={setRegion} />}
      />
      <Card>
        <DataTable
          key={path}
          path={path}
          columns={[
            {
              title: "ID",
              dataIndex: "id",
              render: (id) => <Link to={`/matches/${region}/${id}`}>{id}</Link>,
            },
            { title: "Сервер", dataIndex: "server_id" },
            { title: "Состояние", dataIndex: "status_id", render: matchStatus },
            { title: "Начало", dataIndex: "started_at", render: formatDate },
            { title: "Завершение", dataIndex: "finished_at", render: formatDate },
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
                        method="DELETE"
                        path={`${path}/${row.id}`}
                        danger
                        explanation="Удаление матча. Связанные участия и жалобы защищены ограничениями БД"
                      />
                    </Space>
                  ),
                },
              ]
            : []),
        ]}
        sortFields={sortOptions([
          "id",
          "server_id",
          "status_id",
          "started_at",
          "finished_at",
        ])}
        filter={(change) => (
          <div style={{ width: 220 }}>
            <DictionarySelect
              allowClear
              placeholder="Все состояния"
              path={`/regions/${region}/lookups/match-statuses`}
              onChange={(v) => change("status_id", v)}
            />
          </div>
        )}
        actions={
          writable && (
            <Space wrap>
              <Button type="primary" onClick={() => setSimulating(true)}>
                Имитировать матч
              </Button>
              <Button onClick={() => setEditing(null)}>
                Создать матч вручную
              </Button>
            </Space>
          )
        }
        />
      </Card>
      {simulating && (
        <Modal
          open
          title="Имитировать матч"
          width={760}
          footer={null}
          onCancel={() => !simulationBusy && setSimulating(false)}
          closable={!simulationBusy}
          maskClosable={false}
        >
          <SimulationForm onBusyChange={setSimulationBusy} />
        </Modal>
      )}
      {editing !== undefined && (
        <EditDialog
          title="Матч"
          path={path}
          recordId={editing}
          fields={matchFields(region)}
          prepare={prepareMatch}
          transform={transformMatch}
          onClose={() => setEditing(undefined)}
        />
      )}
    </>
  );
}
