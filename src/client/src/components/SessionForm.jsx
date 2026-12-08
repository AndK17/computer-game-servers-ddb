import { useState } from "react";
import { Button, Form, Input, Select, Space } from "antd";
import { useMutation } from "@tanstack/react-query";
import { request } from "../api/client";
import { useData } from "../lib/data";
import { roles } from "../context/DemoSessionContext";
import RequestError from "./RequestError";
import EditDialog from "./EditDialog";

export const playerFields = (
  <>
    <Form.Item
      name="nickname"
      label="Ник"
      rules={[{ required: true, whitespace: true, max: 32 }]}
    >
      <Input maxLength={32} />
    </Form.Item>
    <Form.Item
      name="email"
      label="Email"
      rules={[{ required: true, type: "email", max: 256 }]}
    >
      <Input maxLength={256} />
    </Form.Item>
  </>
);

export default function SessionForm({
  onSelected,
  initialSession,
  submitLabel = "Открыть приложение",
}) {
  const [form] = Form.useForm();
  const role = Form.useWatch("role", form);
  const [search, setSearch] = useState("");
  const [register, setRegister] = useState(false);
  const regionQuery = useData(
    "/regions",
    undefined,
    ["player", "regional_admin"].includes(role),
  );
  const players = useData("/demo/players", { q: search }, role === "player");
  const mutation = useMutation({
    mutationFn: (values) =>
      request("/demo/context", {
        method: "POST",
        session: {
          role: values.role,
          ...(["player", "regional_admin"].includes(values.role)
            ? { region_id: values.region_id }
            : {}),
          ...(values.role === "player" ? { player_id: values.player_id } : {}),
        },
      }),
    onSuccess: async (result) => {
      await onSelected(result.data);
    },
  });
  return (
    <>
      <Form
        form={form}
        layout="vertical"
        onFinish={(values) => mutation.mutate(values)}
        initialValues={{
          role: initialSession?.role || "central_admin",
          region_id: initialSession?.region_id,
          player_id: initialSession?.player_id,
        }}
        disabled={mutation.isPending}
      >
        <Form.Item name="role" label="Роль" rules={[{ required: true }]}>
          <Select
            options={Object.entries(roles).map(([value, label]) => ({
              value,
              label,
            }))}
          />
        </Form.Item>
        {["player", "regional_admin"].includes(role) && (
          <>
            <RequestError
              error={regionQuery.error}
              retry={() => regionQuery.refetch()}
            />
            <Form.Item
              name="region_id"
              label="Регион"
              rules={[{ required: true }]}
            >
              <Select
                loading={regionQuery.isFetching}
                options={(regionQuery.data?.data || []).map((r) => ({
                  value: r.id,
                  label: r.name,
                }))}
              />
            </Form.Item>
          </>
        )}
        {role === "player" && (
          <>
            <RequestError
              error={players.error}
              retry={() => players.refetch()}
            />
            <Form.Item
              name="player_id"
              label="Игрок — поиск по нику или точному ID"
              rules={[{ required: true }]}
            >
              <Select
                showSearch
                filterOption={false}
                onSearch={setSearch}
                loading={players.isFetching}
                options={[
                  ...new Map(
                    [
                      ...(initialSession?.player_id
                        ? [
                            {
                              id: initialSession.player_id,
                              nickname:
                                initialSession.nickname ||
                                String(initialSession.player_id),
                            },
                          ]
                        : []),
                      ...(players.data?.data || []),
                    ].map((p) => [p.id, p]),
                  ).values(),
                ].map((p) => ({
                  value: p.id,
                  label: `${p.nickname} · ${p.id}`,
                }))}
              />
            </Form.Item>
          </>
        )}
        <RequestError error={mutation.error} />
        <Space wrap>
          <Button type="primary" htmlType="submit" loading={mutation.isPending}>
            {submitLabel}
          </Button>
          <Button onClick={() => setRegister(true)}>Создать демо-игрока</Button>
        </Space>
      </Form>
      {register && (
        <EditDialog
          title="Создать демонстрационного игрока в ЦО"
          path="/demo/players"
          fields={playerFields}
          onClose={() => setRegister(false)}
        />
      )}
    </>
  );
}
