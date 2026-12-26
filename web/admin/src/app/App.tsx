import { lazy, Suspense } from "react";
import { Spin } from "antd";
import { Navigate, Route, Routes } from "react-router-dom";
import { AdminGuard } from "./AdminGuard";
import { AdminLayout } from "./AdminLayout";

const LoginPage = lazy(() => import("../pages/LoginPage").then((module) => ({ default: module.LoginPage })));
const OverviewPage = lazy(() => import("../pages/OverviewPage").then((module) => ({ default: module.OverviewPage })));
const UsersPage = lazy(() => import("../pages/UsersPage").then((module) => ({ default: module.UsersPage })));
const UserDetailPage = lazy(() => import("../pages/UserDetailPage").then((module) => ({ default: module.UserDetailPage })));
const CliInvocationsPage = lazy(() => import("../pages/CliInvocationsPage").then((module) => ({ default: module.CliInvocationsPage })));
const DevicePage = lazy(() => import("../pages/DevicePage").then((module) => ({ default: module.DevicePage })));
const NotFoundPage = lazy(() => import("../pages/NotFoundPage").then((module) => ({ default: module.NotFoundPage })));

export default function App() {
  return (
    <Suspense fallback={<div className="full-screen-center"><Spin size="large" /></div>}>
      <Routes>
        <Route path="/admin/login" element={<LoginPage />} />
        <Route
          path="/admin"
          element={
            <AdminGuard>
              <AdminLayout />
            </AdminGuard>
          }
        >
          <Route index element={<OverviewPage />} />
          <Route path="users" element={<UsersPage />} />
          <Route path="users/:id" element={<UserDetailPage />} />
          <Route path="cli-invocations" element={<CliInvocationsPage />} />
        </Route>
        <Route path="/device" element={<DevicePage />} />
        <Route path="/" element={<Navigate to="/admin" replace />} />
        <Route path="*" element={<NotFoundPage />} />
      </Routes>
    </Suspense>
  );
}
