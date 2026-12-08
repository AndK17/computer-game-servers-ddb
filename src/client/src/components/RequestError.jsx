import { Alert, Button } from "antd";

export default function RequestError({ error, retry }) {
  if (!error) return null;
  return (
    <Alert
      type="error"
      showIcon
      message={error.message}
      description={
        Object.entries(error.fields || {})
          .map(([key, value]) => `${key}: ${value}`)
          .join("; ") || undefined
      }
      action={retry && <Button onClick={retry}>Повторить чтение</Button>}
    />
  );
}
