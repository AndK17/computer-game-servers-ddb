import { useState } from "react";
import { Button, Modal } from "antd";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { request } from "../api/client";
import { useSession } from "../context/DemoSessionContext";
import RequestError from "./RequestError";

export default function ConfirmAction({
  label,
  path,
  body,
  method = "POST",
  explanation,
  danger = false,
  onSuccess,
}) {
  const [open, setOpen] = useState(false);
  const { session } = useSession();
  const client = useQueryClient();
  const mutation = useMutation({
    mutationFn: () => request(path, { session, method, body }),
    onSuccess: async (result) => {
      await client.invalidateQueries({ queryKey: ["api"] });
      onSuccess?.(result);
      setOpen(false);
    },
  });
  return (
    <>
      <Button
        danger={danger}
        onClick={() => {
          mutation.reset();
          setOpen(true);
        }}
      >
        {label}
      </Button>
      <Modal
        open={open}
        title={label}
        okText="Подтвердить"
        cancelText="Отмена"
        onOk={() => mutation.mutate()}
        onCancel={() => !mutation.isPending && setOpen(false)}
        confirmLoading={mutation.isPending}
        okButtonProps={{ danger }}
        maskClosable={false}
        cancelButtonProps={{ disabled: mutation.isPending }}
      >
        <p>{explanation || "Подтвердите изменение данных в БД"}</p>
        <RequestError error={mutation.error} />
      </Modal>
    </>
  );
}
