import { useEffect } from "react";
import { Alert, Button, Form, InputNumber, Table, Typography } from "antd";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { Link } from "react-router-dom";
import { simulateMatch } from "../api/demo";
import { useSession } from "../context/DemoSessionContext";
import RemoteSelect from "../components/RemoteSelect";
import RequestError from "../components/RequestError";
import { statColumns } from "../pages/MatchPage";

export default function SimulationForm({ onBusyChange }) {
  const { session } = useSession();
  const client = useQueryClient();
  const [form] = Form.useForm();
  const mutation = useMutation({
    mutationFn: (values) => simulateMatch(session, session.region_id, values),
    onSuccess: () => client.invalidateQueries({ queryKey: ["api"] }),
  });
  useEffect(() => {
    onBusyChange?.(mutation.isPending);
  }, [mutation.isPending, onBusyChange]);
  return (
    <>
      <Alert
        type="info"
        showIcon
        message="Имитация создаёт реальные записи"
        description="Первый игрок побеждает, второй проигрывает. Одинаковый seed и порядок игроков повторяют показатели, но создают новый матч"
      />
      <Form
        form={form}
        layout="vertical"
        onFinish={(values) => mutation.mutate(values)}
        initialValues={{ seed: 42 }}
        disabled={mutation.isPending}
        className="narrow-form"
      >
        <Form.Item
          name="server_id"
          label="Активный сервер"
          rules={[{ required: true }]}
        >
          <RemoteSelect path={`/regions/${session.region_id}/servers`} />
        </Form.Item>
        <Form.Item
          name="first"
          label="Первый игрок · победа"
          rules={[{ required: true }]}
        >
          <RemoteSelect
            path={`/regions/${session.region_id}/lookups/players`}
            labelKey="nickname"
          />
        </Form.Item>
        <Form.Item
          name="second"
          label="Второй игрок · поражение"
          dependencies={["first"]}
          rules={[
            { required: true },
            ({ getFieldValue }) => ({
              validator: (_, value) =>
                value !== getFieldValue("first")
                  ? Promise.resolve()
                  : Promise.reject(new Error("Выберите другого игрока")),
            }),
          ]}
        >
          <RemoteSelect
            path={`/regions/${session.region_id}/lookups/players`}
            labelKey="nickname"
          />
        </Form.Item>
        <Form.Item
          name="seed"
          label="Seed"
          rules={[{ required: true, type: "integer", min: 0, max: 2147483647 }]}
        >
          <InputNumber min={0} max={2147483647} precision={0} />
        </Form.Item>
        <RequestError error={mutation.error} />
        <Button type="primary" htmlType="submit" loading={mutation.isPending}>
          Создать завершённый матч
        </Button>
      </Form>
      {mutation.data && (
        <>
          <Typography.Title level={3}>
            Матч сохранён:{" "}
            <Link
              to={`/matches/${session.region_id}/${mutation.data.data.match.id}`}
            >
              {mutation.data.data.match.id}
            </Link>
          </Typography.Title>
          <Table
            rowKey="id"
            dataSource={mutation.data.data.participants}
            columns={statColumns}
            pagination={false}
            scroll={{ x: "max-content" }}
          />
        </>
      )}
    </>
  );
}
