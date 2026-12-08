import { sessionKey } from "../lib/session";
import { Navigate, Route, Routes } from "react-router-dom";
import { Result } from "antd";
import { useSession } from "../context/DemoSessionContext";
import AppLayout from "../components/AppLayout";
import SessionPage from "../pages/SessionPage";
import OverviewPage from "../pages/OverviewPage";
import ServersPage from "../pages/ServersPage";
import WorkersPage from "../pages/WorkersPage";
import { PlayersPage, ProfilePage } from "../pages/PlayersPage";
import MatchesPage from "../pages/MatchesPage";
import MatchPage from "../pages/MatchPage";
import HistoryPage from "../pages/HistoryPage";
import ReportsPage, { ReportPage } from "../pages/ReportsPage";
import BansPage from "../pages/BansPage";
import CatalogPage from "../pages/CatalogPage";
import DemoPage from "../pages/DemoPage";
import AnalyticsPage from "../pages/AnalyticsPage";

function Access({ roles, children }) {
  const { session } = useSession();
  return roles.includes(session.role) ? (
    children
  ) : (
    <Result status="403" title="Раздел недоступен выбранной роли" />
  );
}

export default function App() {
  const { session } = useSession();
  if (!session) return <SessionPage />;
  return (
    <Routes key={sessionKey(session)}>
      <Route element={<AppLayout />}>
        <Route index element={<OverviewPage />} />
        <Route path="servers" element={<ServersPage />} />
        <Route path="matches" element={<MatchesPage />} />
        <Route path="matches/:region/:matchId" element={<MatchPage />} />
        <Route
          path="players"
          element={
            <Access roles={["central_admin"]}>
              <PlayersPage />
            </Access>
          }
        />
        <Route
          path="profile"
          element={
            <Access roles={["player"]}>
              <ProfilePage />
            </Access>
          }
        />
        <Route
          path="history"
          element={
            <Access roles={["player"]}>
              <HistoryPage />
            </Access>
          }
        />
        <Route
          path="workers"
          element={
            <Access roles={["central_admin", "regional_admin", "analyst"]}>
              <WorkersPage />
            </Access>
          }
        />
        <Route path="reports" element={<ReportsPage />} />
        <Route path="reports/:reportId" element={<ReportPage />} />
        <Route path="bans" element={<BansPage />} />
        <Route
          path="catalog"
          element={
            <Access roles={["central_admin", "regional_admin", "analyst"]}>
              <CatalogPage />
            </Access>
          }
        />
        <Route
          path="demo"
          element={
            <Access roles={["central_admin", "regional_admin"]}>
              <DemoPage />
            </Access>
          }
        />
        <Route
          path="analytics"
          element={
            <Access roles={["central_admin", "regional_admin", "analyst"]}>
              <AnalyticsPage />
            </Access>
          }
        />
        <Route path="login" element={<Navigate to="/" replace />} />
        <Route
          path="*"
          element={<Result status="404" title="Страница не найдена" />}
        />
      </Route>
    </Routes>
  );
}
