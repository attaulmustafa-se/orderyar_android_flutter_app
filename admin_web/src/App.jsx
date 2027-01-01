import { lazy, Suspense } from 'react';
import { Navigate, Route, Routes } from 'react-router-dom';
import AdminGuard from './components/AdminGuard.jsx';
import AdminLayout from './layouts/AdminLayout.jsx';

// Route-level code splitting for faster initial load
const ActivityLogPage = lazy(() => import('./pages/ActivityLogPage.jsx'));
const BannersPage = lazy(() => import('./pages/BannersPage.jsx'));
const CancellationsPage = lazy(() => import('./pages/CancellationsPage.jsx'));
const DashboardPage = lazy(() => import('./pages/DashboardPage.jsx'));
const DealsPage = lazy(() => import('./pages/DealsPage.jsx'));
const FeedbackPage = lazy(() => import('./pages/FeedbackPage.jsx'));
const InventoryPage = lazy(() => import('./pages/InventoryPage.jsx'));
const LoginPage = lazy(() => import('./pages/LoginPage.jsx'));
const MenuItemFormPage = lazy(() => import('./pages/MenuItemFormPage.jsx'));
const MenuManagePage = lazy(() => import('./pages/MenuManagePage.jsx'));
const NotificationsPage = lazy(() => import('./pages/NotificationsPage.jsx'));
const OrderDetailPage = lazy(() => import('./pages/OrderDetailPage.jsx'));
const OrdersPage = lazy(() => import('./pages/OrdersPage.jsx'));
const PromoVideoPage = lazy(() => import('./pages/PromoVideoPage.jsx'));
const QRManagementPage = lazy(() => import('./pages/QRManagementPage.jsx'));
const ReportsPage = lazy(() => import('./pages/ReportsPage.jsx'));
const SettingsPage = lazy(() => import('./pages/SettingsPage.jsx'));
const SubscriptionPage = lazy(() => import('./pages/SubscriptionPage.jsx'));
const VouchersPage = lazy(() => import('./pages/VouchersPage.jsx'));

function PageFallback() {
  return (
    <div className="space-y-4 animate-pulse">
      <div className="h-8 w-56 rounded-xl bg-[#EAE3D9]" />
      <div className="h-4 w-80 rounded-lg bg-[#EAE3D9]" />
      <div className="h-64 w-full rounded-2xl border border-[#E6DFD5] bg-white" />
    </div>
  );
}

export default function App() {
  return (
    <Suspense fallback={<div className="min-h-screen p-8 bg-[#F6F5F3]"><PageFallback /></div>}>
      <Routes>
        <Route path="/login" element={<LoginPage />} />
        <Route
          element={
            <AdminGuard>
              <AdminLayout />
            </AdminGuard>
          }
        >
          <Route path="/" element={<Suspense fallback={<PageFallback />}><DashboardPage /></Suspense>} />
          <Route path="/menu" element={<Suspense fallback={<PageFallback />}><MenuManagePage /></Suspense>} />
          <Route path="/menu/new" element={<Suspense fallback={<PageFallback />}><MenuItemFormPage /></Suspense>} />
          <Route path="/menu/:id/edit" element={<Suspense fallback={<PageFallback />}><MenuItemFormPage /></Suspense>} />
          <Route path="/banners" element={<Suspense fallback={<PageFallback />}><BannersPage /></Suspense>} />
          <Route path="/video" element={<Suspense fallback={<PageFallback />}><PromoVideoPage /></Suspense>} />
          <Route path="/deals" element={<Suspense fallback={<PageFallback />}><DealsPage /></Suspense>} />
          <Route path="/notifications" element={<Suspense fallback={<PageFallback />}><NotificationsPage /></Suspense>} />
          <Route path="/inventory" element={<Suspense fallback={<PageFallback />}><InventoryPage /></Suspense>} />
          <Route path="/orders" element={<Suspense fallback={<PageFallback />}><OrdersPage /></Suspense>} />
          <Route path="/orders/:orderRef" element={<Suspense fallback={<PageFallback />}><OrderDetailPage /></Suspense>} />
          <Route path="/cancellations" element={<Suspense fallback={<PageFallback />}><CancellationsPage /></Suspense>} />
          <Route path="/feedback" element={<Suspense fallback={<PageFallback />}><FeedbackPage /></Suspense>} />
          <Route path="/activity" element={<Suspense fallback={<PageFallback />}><ActivityLogPage /></Suspense>} />
          <Route path="/vouchers" element={<Suspense fallback={<PageFallback />}><VouchersPage /></Suspense>} />
          <Route path="/qr" element={<Suspense fallback={<PageFallback />}><QRManagementPage /></Suspense>} />
          <Route path="/reports" element={<Suspense fallback={<PageFallback />}><ReportsPage /></Suspense>} />
          <Route path="/subscription" element={<Suspense fallback={<PageFallback />}><SubscriptionPage /></Suspense>} />
          <Route path="/settings" element={<Suspense fallback={<PageFallback />}><SettingsPage /></Suspense>} />
        </Route>
        <Route path="*" element={<Navigate to="/" replace />} />
      </Routes>
    </Suspense>
  );
}
