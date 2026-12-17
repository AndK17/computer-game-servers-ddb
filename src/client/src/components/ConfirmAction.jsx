import { useState } from "react";
import { Button, Modal } from "antd";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { request } from "../api/client";
import { useSession } from "../context/DemoSessionContext";
import RequestError from "./RequestError";

export default function ConfirmAction(props) {
  const [open, setOpen] = useState(false);
  return (
    <>
      <Button danger={props.danger} onClick={() => setOpen(true)}>
        {props.label}
      </Button>
      <ConfirmActionDialog
        {...props}
        open={open}
        onClose={() => setOpen(false)}
      />
    </>
  );
}

export function ConfirmActionDialog({
  label,
  path,
  body,
  method = "POST",
  explanation,
  danger = false,
  onSuccess,
  open,
  onClose,
}) {
  const { session } = useSession();
  const client = useQueryClient();
  const mutation = useMutation({
    mutationFn: () => request(path, { session, method, body }),
    onSuccess: async (result) => {
      await client.invalidateQueries({ queryKey: ["api"] });
      onSuccess?.(result);
      onClose();
    },
  });
  return (
    <Modal
      open={open}
      title={label}
      okText="Подтвердить"
      cancelText="Отмена"
      onOk={() => mutation.mutate()}
      onCancel={() => {
        if (mutation.isPending) return;
        mutation.reset();
        onClose();
      }}
      confirmLoading={mutation.isPending}
      okButtonProps={{ danger }}
      maskClosable={false}
      cancelButtonProps={{ disabled: mutation.isPending }}
    >
      <p>{explanation || "Подтвердите изменение данных в БД"}</p>
      <RequestError error={mutation.error} />
    </Modal>
  );
}
