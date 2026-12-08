import { Form, Input, InputNumber } from "antd";
import DictionarySelect from "../components/DictionarySelect";

export function serverFields(region) {
  return (
    <>
      <Form.Item
        name="name"
        label="Название"
        rules={[{ required: true, whitespace: true, max: 64 }]}
      >
        <Input maxLength={64} />
      </Form.Item>
      {addressFields()}
      <Form.Item name="status_id" label="Статус" rules={[{ required: true }]}>
        <DictionarySelect path={`/regions/${region}/lookups/server-statuses`} />
      </Form.Item>
    </>
  );
}

function addressFields() {
  return (
    <>
      <Form.Item
        name="host"
        label="Хост"
        rules={[{ required: true, whitespace: true, max: 256 }]}
      >
        <Input maxLength={256} />
      </Form.Item>
      <Form.Item
        name="port"
        label="Порт"
        rules={[{ required: true, type: "integer", min: 1, max: 65535 }]}
      >
        <InputNumber min={1} max={65535} precision={0} />
      </Form.Item>
    </>
  );
}

export function workerFields(region) {
  return (
    <>
      <p>
        Сочетание хоста и порта должно быть уникальным во всех регионах.
        Межрегиональный конфликт может обнаружиться при консолидации.
      </p>
      {addressFields()}
      <Form.Item
        name="model_name"
        label="Модель"
        rules={[{ required: true, whitespace: true, max: 128 }]}
      >
        <Input maxLength={128} />
      </Form.Item>
      <Form.Item
        name="model_version"
        label="Версия"
        rules={[{ required: true, whitespace: true, max: 32 }]}
      >
        <Input maxLength={32} />
      </Form.Item>
      <Form.Item name="status_id" label="Статус" rules={[{ required: true }]}>
        <DictionarySelect path={`/regions/${region}/lookups/worker-statuses`} />
      </Form.Item>
    </>
  );
}
