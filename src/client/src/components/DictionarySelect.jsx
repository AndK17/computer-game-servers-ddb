import { Select, Space } from "antd";
import { useData } from "../lib/data";
import RequestError from "./RequestError";

export default function DictionarySelect({ path, value, onChange, ...props }) {
  const query = useData(path);
  const options = (query.data?.data || []).map((row) => ({
    value: row.id,
    label: `${row.description || row.name} · ${row.id}`,
  }));
  if (value != null && !options.some((option) => option.value === value)) {
    options.push({
      value,
      label: `ID ${value} (недоступен для нового выбора)`,
      disabled: true,
    });
  }
  return (
    <Space direction="vertical" style={{ width: "100%" }}>
      <Select
        {...props}
        style={{ width: "100%" }}
        value={value}
        onChange={onChange}
        loading={query.isFetching}
        options={options}
      />
      <RequestError error={query.error} retry={() => query.refetch()} />
    </Space>
  );
}
