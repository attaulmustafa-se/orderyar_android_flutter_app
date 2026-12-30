import { Navigate, Route, Routes } from 'react-router-dom';
import AdminGuard from './components/AdminGuard.jsx';
import AdminLayout from './layouts/AdminLayout.jsx';
import ActivityLogPage from './pages/ActivityLogPage.jsx';
import CancellationsPage from './pages/CancellationsPage.jsx';
import DashboardPage from './pages/DashboardPage.jsx';
import InventoryPage from './pages/InventoryPage.jsx';
import LoginPage from './pages/LoginPage.jsx';
import MenuItemFormPage from './pages/MenuItemFormPage.jsx';
import MenuManagePage from './pages/MenuManagePage.jsx';
import OrderDetailPage from './pages/OrderDetailPage.jsx';
import OrdersPage from './pages/OrdersPage.jsx';
import QRManagementPage from './pages/QRManagementPage.jsx';
import ReportsPage from './pages/ReportsPage.jsx';
import SettingsPage from './pages/SettingsPage.jsx';
import SubscriptionPage from './pages/SubscriptionPage.jsx';
import VouchersPage from './pages/VouchersPage.jsx';

export default function App() {
  return (
    <Routes>
      <Route path="/login" element={<LoginPage />} />
      <Route
        element={
          <AdminGuard>
            <AdminLayout />
          </AdminGuard>
        }
      >
        <Route path="/" element={<DashboardPage />} />
        <Route path="/menu" element={<MenuManagePage />} />
        <Route path="/menu/new" element={<MenuItemFormPage />} />
        <Route path="/menu/:id/edit" element={<MenuItemFormPage />} />
        <Route path="/inventory" element={<InventoryPage />} />
        <Route path="/orders" element={<OrdersPage />} />
        <Route path="/orders/:orderRef" element={<OrderDetailPage />} />
        <Route path="/cancellations" element={<CancellationsPage />} />
        <Route path="/activity" element={<ActivityLogPage />} />
        <Route path="/vouchers" element={<VouchersPage />} />
        <Route path="/qr" element={<QRManagementPage />} />
        <Route path="/reports" element={<ReportsPage />} />
        <Route path="/subscription" element={<SubscriptionPage />} />
        <Route path="/settings" element={<SettingsPage />} />
      </Route>
      <Route path="*" element={<Navigate to="/" replace />} />
    </Routes>
  );
}
