import { Select, Tag } from "antd";
import { regions, useSession } from "../context/DemoSessionContext";

export default function RegionPicker({ value, onChange, central = false }) {
  const { session } = useSession();
  if (session.role === "regional_admin")
    return (
      <Tag color="blue">
        {regions.find((r) => r.value === session.region_id)?.label}
      </Tag>
    );
  return (
    <Select
      aria-label="Источник данных"
      value={value}
      onChange={onChange}
      style={{ minWidth: 200 }}
      options={[
        ...(central ? [{ value: "central", label: "Центральный узел" }] : []),
        ...regions,
      ]}
    />
  );
}
