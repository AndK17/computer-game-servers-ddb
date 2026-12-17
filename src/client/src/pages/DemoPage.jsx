import { useState } from "react";
import {
  Button,
  Card,
  ConfigProvider,
  Modal,
  Select,
  Space,
  Table,
} from "antd";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { exchange } from "../api/demo";
import { regions, useSession } from "../context/DemoSessionContext";
import PageHeader from "../components/PageHeader";
import RequestError from "../components/RequestError";
import SimulationForm from "../features/SimulationForm";

export default function DemoPage() {
  const { session } = useSession();
  const [selected, setSelected] = useState([1, 2, 3]);
  const [operation, setOperation] = useState(null);
  const client = useQueryClient();
  const exchangeMutation = useMutation({
    mutationFn: () => exchange(session, operation, selected),
    onSuccess: async () => {
      await client.invalidateQueries({ queryKey: ["api"] });
      setOperation(null);
    },
  });
  return (
    <>
      <PageHeader title="Демонстрационные операции" />
      <Card>
        {session.role === "regional_admin" ? (
          <ConfigProvider componentSize="middle">
            <SimulationForm />
          </ConfigProvider>
        ) : (
          <>
            <p>
              Операции выполняются отдельно для каждого региона. Ошибка одного
              не отменяет успешные результаты других.
            </p>
            <Space wrap className="table-tools">
              <Select
                mode="multiple"
                aria-label="Регионы обмена"
                options={regions}
                value={selected}
                onChange={setSelected}
                style={{ minWidth: 350 }}
              />
              <Button
                disabled={!selected.length}
                onClick={() => {
                  exchangeMutation.reset();
                  setOperation("consolidate");
                }}
              >
                Консолидировать
              </Button>
              <Button
                disabled={!selected.length}
                onClick={() => {
                  exchangeMutation.reset();
                  setOperation("dictionaries");
                }}
              >
                Обновить снимки справочников
              </Button>
            </Space>
            {exchangeMutation.data && (
              <Table
                size="middle"
                rowKey="region_id"
                pagination={false}
                dataSource={exchangeMutation.data.data}
                columns={[
                  { title: "Регион", dataIndex: "region_id" },
                  {
                    title: "Результат",
                    dataIndex: "ok",
                    render: (ok) => (ok ? "Успешно" : "Ошибка"),
                  },
                  { title: "Сообщение", dataIndex: "message" },
                ]}
              />
            )}
            {operation && (
              <Modal
                open
                title="Подтвердите межузловой обмен"
                okText="Выполнить"
                cancelText="Отмена"
                confirmLoading={exchangeMutation.isPending}
                onOk={() => exchangeMutation.mutate()}
                onCancel={() =>
                  !exchangeMutation.isPending && setOperation(null)
                }
                maskClosable={false}
              >
                <p>
                  {operation === "consolidate"
                    ? "Консолидация исполнителей и жалоб в ЦО"
                    : "Обновление региональных снимков"}{" "}
                  · регионы: {selected.join(", ")}
                </p>
                <RequestError error={exchangeMutation.error} />
              </Modal>
            )}
          </>
        )}
      </Card>
    </>
  );
}
