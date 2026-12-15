import { Card } from "antd";
import { Link } from "react-router-dom";
import { useSession } from "../context/DemoSessionContext";
import { formatDate } from "../lib/data";
import PageHeader from "../components/PageHeader";
import DataTable from "../components/DataTable";
import ConfirmAction from "../components/ConfirmAction";

export default function BansPage() {
  const { session } = useSession();
  const central = ["central_admin", "analyst"].includes(session.role);
  return (
    <>
      <PageHeader
        title="Блокировки"
        subtitle={`Источник: ${central ? "центральные баны" : "региональная копия блокировок"}`}
      />
      <Card>
        <DataTable
        path={central ? "/bans" : `/regions/${session.region_id}/bans`}
        rowKey="player_id"
        defaultSort={central ? "created_at" : "id"}
        defaultOrder={central ? "desc" : "asc"}
        columns={[
          { title: "Игрок", dataIndex: "player_id" },
          { title: "Причина", dataIndex: "reason" },
          { title: "Создана", dataIndex: "created_at", render: formatDate },
          ...(central
            ? [
                {
                  title: "Основание",
                  dataIndex: "report_id",
                  render: (id) => id && <Link to={`/reports/${id}`}>{id}</Link>,
                },
                { title: "Регион", dataIndex: "region_id" },
                {
                  title: "Исполнитель",
                  dataIndex: "worker_id",
                  render: (id) => id ?? "Не назначен",
                },
              ]
            : []),
          ...(session.role === "central_admin"
            ? [
                {
                  title: "Действия",
                  fixed: "right",
                  render: (_, row) => (
                    <ConfirmAction
                      label="Снять блокировку"
                      path={`/bans/${row.player_id}/revoke`}
                      danger
                      explanation="Вызвать процедуру unban_player? При частичном отказе уже завершённые региональные действия не откатываются. После успеха дождитесь репликации удаления"
                    />
                  ),
                },
              ]
            : []),
        ]}
        sortFields={[
          { value: "id", label: "Игрок" },
          { value: "created_at", label: "Дата" },
        ]}
        />
      </Card>
    </>
  );
}
