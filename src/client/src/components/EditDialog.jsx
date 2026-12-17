import { useEffect, useState } from "react";
import { Form, Modal, Spin } from "antd";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { request } from "../api/client";
import { useSession } from "../context/DemoSessionContext";
import { changedFields, useData } from "../lib/data";
import RequestError from "./RequestError";

export default function EditDialog({
  title,
  path,
  recordId,
  initialValues,
  fields,
  onClose,
  transform = (v) => v,
  prepare = (v) => v,
  onSaved,
  readPath,
}) {
  const { session } = useSession();
  const [form] = Form.useForm();
  const client = useQueryClient();
  const editing = recordId != null;
  const source = useData(editing ? readPath || `${path}/${recordId}` : null);
  const [unchanged, setUnchanged] = useState(false);
  useEffect(() => {
    if (!editing) form.setFieldsValue(initialValues || {});
    else if (source.data) form.setFieldsValue(prepare(source.data.data));
  }, [source.data, editing]);
  const mutation = useMutation({
    mutationFn: (body) =>
      request(editing ? `${path}/${recordId}` : path, {
        session,
        method: editing ? "PATCH" : "POST",
        body,
      }),
    onSuccess: async (result) => {
      await client.invalidateQueries({ queryKey: ["api"] });
      onSaved?.(result.data);
      onClose();
    },
    onError: (error) =>
      form.setFields(
        Object.entries(error.fields || {}).map(([name, message]) => ({
          name,
          errors: [message],
        })),
      ),
  });
  function submit(values) {
    const transformed = transform(values);
    const body = editing
      ? changedFields(transformed, transform(prepare(source.data.data)))
      : transformed;
    if (Object.keys(body).length === 0) {
      setUnchanged(true);
      return;
    }
    setUnchanged(false);
    mutation.mutate(body);
  }
  return (
    <Modal
      title={title}
      open
      onCancel={() => !mutation.isPending && onClose()}
      onOk={() => form.submit()}
      confirmLoading={mutation.isPending}
      okText="Сохранить"
      cancelText="Отмена"
      maskClosable={false}
      okButtonProps={{
        disabled: editing && (!source.data || source.isFetching),
      }}
      cancelButtonProps={{ disabled: mutation.isPending }}
    >
      <RequestError error={source.error} retry={() => source.refetch()} />
      <RequestError error={mutation.error} />
      {unchanged && <p>Нет изменённых полей</p>}
      {editing && source.isPending ? (
        <Spin />
      ) : (
        <Form
          form={form}
          layout="vertical"
          onFinish={submit}
          disabled={mutation.isPending}
        >
          {fields}
        </Form>
      )}
    </Modal>
  );
}
