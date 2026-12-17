import { useEffect, useState } from "react";
import { Select, Space } from "antd";
import { useData } from "../lib/data";
import RequestError from "./RequestError";

export default function RemoteSelect({
  path,
  value,
  onChange,
  labelKey = "name",
  ...props
}) {
  const [search, setSearch] = useState("");
  const [q, setQ] = useState("");
  useEffect(() => {
    const timer = setTimeout(() => setQ(search), 250);
    return () => clearTimeout(timer);
  }, [search]);
  const list = useData(path, { q, page_size: 20 });
  const selected = useData(
    path,
    { ids: value == null ? [] : [value], page_size: 100 },
    value != null,
  );
  const records = new Map(
    [...(selected.data?.data || []), ...(list.data?.data || [])].map((row) => [
      row.id,
      row,
    ]),
  );
  return (
    <Space direction="vertical" style={{ width: "100%" }}>
      <Select
        {...props}
        style={{ width: "100%" }}
        value={value}
        onChange={onChange}
        showSearch
        filterOption={false}
        onSearch={setSearch}
        loading={list.isFetching || selected.isFetching}
        options={[...records.values()].map((row) => ({
          value: row.id,
          label: `${row[labelKey]} · ${row.id}`,
        }))}
      />
      <RequestError
        error={list.error || selected.error}
        retry={() => {
          list.refetch();
          if (value != null) selected.refetch();
        }}
      />
    </Space>
  );
}
