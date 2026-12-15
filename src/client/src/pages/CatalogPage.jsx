import { useState } from "react";
import {
  Button,
  Card,
  Form,
  Input,
  InputNumber,
  Modal,
  Select,
  Space,
  Switch,
  Table,
} from "antd";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { request } from "../api/client";
import { useSession } from "../context/DemoSessionContext";
import { changedFields, useData } from "../lib/data";
import PageHeader from "../components/PageHeader";
import RequestError from "../components/RequestError";

const dictionaries = [
  ["server_statuses", "Состояния серверов"],
  ["worker_statuses", "Состояния исполнителей"],
  ["match_statuses", "Состояния матчей"],
  ["player_match_results", "Результаты игроков"],
  ["report_statuses", "Состояния жалоб"],
  ["report_reasons", "Причины жалоб"],
];

export default function CatalogPage() {
  const { session } = useSession();
  const [name, setName] = useState("server_statuses");
  const [editing, setEditing] = useState(undefined);
  const [search, setSearch] = useState("");
  const [form] = Form.useForm();
  const [readError, setReadError] = useState(null);
  const [reading, setReading] = useState(false);
  const client = useQueryClient();
  const path =
    session.role === "regional_admin"
      ? `/regions/${session.region_id}/dictionaries/${name}`
      : `/dictionaries/${name}`;
  const query = useData(path);
  const writable = session.role === "central_admin";
  const mutation = useMutation({
    mutationFn: (body) =>
      request(
        editing === null
          ? "/dictionaries/report_reasons"
          : `/dictionaries/${name}/${editing.id}`,
        { session, method: editing === null ? "POST" : "PATCH", body },
      ),
    onSuccess: async () => {
      await client.invalidateQueries({ queryKey: ["api"] });
      setEditing(undefined);
    },
    onError: (error) =>
      form.setFields(
        Object.entries(error.fields || {}).map(([key, message]) => ({
          name: key,
          errors: [message],
        })),
      ),
  });
  async function edit(id) {
    setReading(true);
    setReadError(null);
    mutation.reset();
    try {
      const fresh = await request(path, { session });
      const row = fresh.data.find((item) => item.id === id);
      if (!row) throw new Error("Запись больше не доступна");
      form.resetFields();
      form.setFieldsValue(row);
      setEditing(row);
    } catch (error) {
      setReadError(error);
    } finally {
      setReading(false);
    }
  }
  function save(values) {
    const body = editing === null ? values : changedFields(values, editing);
    if (!Object.keys(body).length) {
      setEditing(undefined);
      return;
    }
    mutation.mutate(body);
  }
  return (
    <>
      <PageHeader
        title="Справочники"
        subtitle={`Источник: ${session.role === "regional_admin" ? "региональный снимок" : "центральный оригинал"}`}
      />
      <Card>
        <Space wrap className="table-tools">
          <Select
            value={name}
            onChange={(v) => {
              setName(v);
              setSearch("");
            }}
            options={dictionaries.map(([value, label]) => ({ value, label }))}
            style={{ width: 260 }}
          />
          <Input.Search
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Название или описание"
            allowClear
          />
          <Button onClick={() => query.refetch()} loading={query.isFetching}>
            Обновить
          </Button>
          {writable && name === "report_reasons" && (
            <Button
              onClick={() => {
                form.resetFields();
                form.setFieldsValue({ active: true });
                mutation.reset();
                setEditing(null);
              }}
            >
              Добавить причину
            </Button>
          )}
        </Space>
        <RequestError
          error={query.error || readError}
          retry={() => query.refetch()}
        />
        {!query.error && (
          <Table
            size="middle"
            key={`${name}:${search}`}
            rowKey="id"
            loading={query.isFetching || reading}
            dataSource={(query.data?.data || []).filter((row) =>
              `${row.name} ${row.description}`
                .toLowerCase()
                .includes(search.toLowerCase()),
            )}
            scroll={{ x: "max-content" }}
            pagination={{
              pageSizeOptions: [10, 20, 50],
              showSizeChanger: true,
              defaultPageSize: 20,
            }}
            columns={[
              { title: "ID", dataIndex: "id", sorter: (a, b) => a.id - b.id },
              {
                title: "Название",
                dataIndex: "name",
                sorter: (a, b) => a.name.localeCompare(b.name),
              },
              { title: "Описание", dataIndex: "description" },
              {
                title: "Доступность",
                dataIndex: "active",
                render: (v) => (v ? "Доступна" : "Отключена"),
              },
              ...(writable
                ? [
                    {
                      title: "Действия",
                      fixed: "right",
                      render: (_, row) => (
                        <Button onClick={() => edit(row.id)}>Изменить</Button>
                      ),
                    },
                  ]
                : []),
            ]}
          />
        )}
      </Card>
      {editing !== undefined && (
        <Modal
          open
          title="Запись справочника"
          onCancel={() => !mutation.isPending && setEditing(undefined)}
          onOk={() => form.submit()}
          confirmLoading={mutation.isPending}
          okText="Сохранить"
          cancelText="Отмена"
          maskClosable={false}
        >
          <RequestError error={mutation.error} />
          <Form
            form={form}
            layout="vertical"
            onFinish={save}
            disabled={mutation.isPending}
          >
            {editing === null && (
              <Form.Item
                name="id"
                label="Новый ID причины"
                rules={[
                  { required: true, type: "integer", min: 1, max: 32767 },
                ]}
              >
                <InputNumber min={1} max={32767} precision={0} />
              </Form.Item>
            )}
            <Form.Item
              name="name"
              label="Название"
              rules={[{ required: true, whitespace: true, max: 64 }]}
            >
              <Input maxLength={64} />
            </Form.Item>
            <Form.Item
              name="description"
              label="Описание"
              rules={[{ required: true, max: 10000 }]}
            >
              <Input.TextArea maxLength={10000} />
            </Form.Item>
            <Form.Item
              name="active"
              label="Доступность"
              valuePropName="checked"
            >
              <Switch />
            </Form.Item>
          </Form>
        </Modal>
      )}
    </>
  );
}
