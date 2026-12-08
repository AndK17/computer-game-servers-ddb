import { Form, Input, InputNumber } from "antd";
import RemoteSelect from "../components/RemoteSelect";
import DictionarySelect from "../components/DictionarySelect";
import { localDate } from "../lib/data";

export function matchFields(region) {
  return (
    <>
      <Form.Item
        name="server_id"
        label="Сервер региона"
        rules={[{ required: true }]}
      >
        <RemoteSelect path={`/regions/${region}/servers`} />
      </Form.Item>
      <Form.Item
        name="status_id"
        label="Состояние"
        rules={[{ required: true }]}
      >
        <DictionarySelect path={`/regions/${region}/lookups/match-statuses`} />
      </Form.Item>
      <p>
        Дата и время вводятся в часовом поясе браузера:{" "}
        {Intl.DateTimeFormat().resolvedOptions().timeZone}
      </p>
      <Form.Item name="started_at" label="Начало">
        <Input type="datetime-local" step="1" />
      </Form.Item>
      <Form.Item name="finished_at" label="Завершение">
        <Input type="datetime-local" step="1" />
      </Form.Item>
    </>
  );
}

export function prepareMatch(row) {
  return {
    ...row,
    started_at: localDate(row.started_at),
    finished_at: localDate(row.finished_at),
  };
}

export function transformMatch(values) {
  return {
    ...values,
    started_at: values.started_at
      ? new Date(values.started_at).toISOString()
      : null,
    finished_at: values.finished_at
      ? new Date(values.finished_at).toISOString()
      : null,
  };
}

export function statsFields(region, editing) {
  return (
    <>
      {!editing && (
        <Form.Item
          name="player_id"
          label="Игрок региональной копии"
          rules={[{ required: true }]}
        >
          <RemoteSelect
            path={`/regions/${region}/lookups/players`}
            labelKey="nickname"
          />
        </Form.Item>
      )}
      <Form.Item
        name="result_id"
        label="Результат"
        rules={[{ required: true }]}
      >
        <DictionarySelect
          path={`/regions/${region}/lookups/player-match-results`}
        />
      </Form.Item>
      {[
        ["kills", "Убийства"],
        ["deaths", "Смерти"],
        ["assists", "Помощь"],
        ["score", "Очки"],
      ].map(([key, label]) => (
        <Form.Item
          key={key}
          name={key}
          label={label}
          rules={[{ required: true, type: "integer", min: 0, max: 2147483647 }]}
        >
          <InputNumber min={0} max={2147483647} precision={0} />
        </Form.Item>
      ))}
    </>
  );
}
