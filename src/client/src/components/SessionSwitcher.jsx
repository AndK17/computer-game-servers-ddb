import { useState } from "react";
import { Button, Dropdown, Modal, Spin } from "antd";
import { useIsMutating, useMutation } from "@tanstack/react-query";
import { useLocation, useNavigate } from "react-router-dom";
import { request } from "../api/client";
import { roles, regions, useSession } from "../context/DemoSessionContext";
import { destinationForSession, sessionKey } from "../lib/session";
import SessionForm from "./SessionForm";
import RequestError from "./RequestError";

function label(session) {
  return [
    roles[session.role],
    session.region_name ||
      regions.find((r) => r.value === session.region_id)?.label,
    session.player_id &&
      `${session.nickname || "Игрок"} · ${session.player_id}`,
  ]
    .filter(Boolean)
    .join(" · ");
}

export default function SessionSwitcher() {
  const { session, recentSessions, changeSession } = useSession();
  const [choosing, setChoosing] = useState(false);
  const location = useLocation();
  const navigate = useNavigate();
  const mutations = useIsMutating();
  async function selectSession(next) {
    const path = destinationForSession(location.pathname, next);
    await changeSession(next);
    setChoosing(false);
    navigate(path, { replace: true });
  }
  const mutation = useMutation({
    mutationFn: (next) =>
      request("/demo/context", { method: "POST", session: next }),
    onSuccess: (result) => selectSession(result.data),
  });
  const choices = [
    ...new Map(
      [
        session,
        ...recentSessions,
        { role: "central_admin" },
        { role: "analyst" },
      ].map((item) => [sessionKey(item), item]),
    ).values(),
  ];
  const items = choices.map((item) => ({
    key: sessionKey(item),
    label: label(item),
    disabled: sessionKey(item) === sessionKey(session),
  }));
  items.push(
    { type: "divider" },
    { key: "other", label: "Выбрать другой режим…" },
  );
  function choose({ key }) {
    if (mutations) return;
    if (key === "other") setChoosing(true);
    else mutation.mutate(choices.find((item) => sessionKey(item) === key));
  }
  return (
    <>
      <Dropdown
        trigger={["click"]}
        menu={{ items, onClick: choose }}
        disabled={mutations > 0}
      >
        <Button disabled={mutations > 0}>Сменить режим ▾</Button>
      </Dropdown>
      <Modal
        open={choosing}
        title="Выбрать режим"
        footer={null}
        maskClosable={false}
        onCancel={() => !mutations && setChoosing(false)}
        closable={!mutations}
      >
        {choosing && (
          <SessionForm
            initialSession={session}
            onSelected={selectSession}
            submitLabel="Переключиться"
          />
        )}
      </Modal>
      <Modal
        open={mutation.isPending || mutation.isError}
        title="Переключение режима"
        footer={null}
        closable={!mutation.isPending}
        maskClosable={false}
        onCancel={() => mutation.reset()}
      >
        {mutation.isPending && (
          <Spin tip="Проверка выбранного режима">
            <div style={{ minHeight: 60 }} />
          </Spin>
        )}
        <RequestError error={mutation.error} />
        {mutation.isError && (
          <Button onClick={() => mutation.mutate(mutation.variables)}>
            Повторить
          </Button>
        )}
      </Modal>
    </>
  );
}
