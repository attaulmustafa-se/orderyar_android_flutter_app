import apiClient from './client.js';

export async function loginAdmin(payload) {
  const { data } = await apiClient.post('/auth/login', payload);
  return data;
}

export async function fetchCurrentUser() {
  const { data } = await apiClient.get('/auth/me');
  return data;
}

// Categories
export async function fetchAllCategories() {
  const { data } = await apiClient.get('/categories', { params: { active_only: false } });
  return data;
}
export async function createCategory(payload) {
  const { data } = await apiClient.post('/categories', payload);
  return data;
}
export async function updateCategory(categoryId, payload) {
  const { data } = await apiClient.patch(`/categories/${categoryId}`, payload);
  return data;
}
export async function deleteCategory(categoryId) {
  const { data } = await apiClient.delete(`/categories/${categoryId}`);
  return data;
}

// Menu
export async function fetchMenuItems() {
  const { data } = await apiClient.get('/menu');
  return data;
}
export async function fetchMenuItemById(itemId) {
  const { data } = await apiClient.get(`/menu/${itemId}`);
  return data;
}
export async function createMenuItem(payload) {
  const { data } = await apiClient.post('/menu', payload);
  return data;
}
export async function updateMenuItem(itemId, payload) {
  const { data } = await apiClient.patch(`/menu/${itemId}`, payload);
  return data;
}
export async function toggleMenuAvailability(itemId, isAvailable) {
  const body = isAvailable !== undefined ? { is_available: isAvailable } : undefined;
  const { data } = await apiClient.patch(`/menu/${itemId}/availability`, body);
  return data;
}
export async function deleteMenuItem(itemId) {
  const { data } = await apiClient.delete(`/menu/${itemId}`);
  return data;
}

// Inventory
export async function fetchInventory({ lowStockOnly = false } = {}) {
  const { data } = await apiClient.get('/inventory', { params: { low_stock_only: lowStockOnly } });
  return data;
}
export async function updateStock(menuItemId, payload) {
  const { data } = await apiClient.patch(`/inventory/${menuItemId}`, payload);
  return data;
}

// Orders
export async function fetchAllOrders({ status, limit = 100 } = {}) {
  const params = { limit };
  if (status) params.status = status;
  const { data } = await apiClient.get('/orders', { params });
  return data;
}
export async function fetchOrderByRef(orderRef) {
  const { data } = await apiClient.get(`/orders/${encodeURIComponent(orderRef)}`);
  return data;
}
export async function updateOrderStatus(orderId, { status, note }) {
  const { data } = await apiClient.patch(`/orders/${orderId}/status`, { status, note });
  return data;
}

// Reports
export async function fetchDailySales(days = 7) {
  const { data } = await apiClient.get('/reports/daily-sales', { params: { days } });
  return data;
}
export async function fetchMonthlySales(months = 6) {
  const { data } = await apiClient.get('/reports/monthly-sales', { params: { months } });
  return data;
}
export async function fetchTotalOrdersReport() {
  const { data } = await apiClient.get('/reports/total-orders');
  return data;
}
export async function fetchBestSellingItems(limit = 5) {
  const { data } = await apiClient.get('/reports/best-selling-items', { params: { limit } });
  return data;
}

// Simulated Subscription
export async function fetchSubscriptionPlans() {
  const { data } = await apiClient.get('/settings/plans');
  return data;
}
export async function fetchCurrentSubscription() {
  const { data } = await apiClient.get('/settings/subscription');
  return data;
}
export async function updateSubscription(payload) {
  const { data } = await apiClient.patch('/settings/subscription', payload);
  return data;
}

// Restaurant Settings & Health
export async function fetchRestaurantSettings() {
  const { data } = await apiClient.get('/settings/restaurant');
  return data;
}
export async function updateRestaurantSettings(payload) {
  const { data } = await apiClient.patch('/settings/restaurant', payload);
  return data;
}
export async function fetchApiHealth() {
  const { data } = await apiClient.get('/health');
  return data;
}

// Cancellation Requests
export async function fetchCancellationRequests(status) {
  const params = status ? { status } : undefined;
  const { data } = await apiClient.get('/admin/cancellations', { params });
  return data;
}
export async function approveCancellation(requestId, note) {
  const { data } = await apiClient.patch(`/admin/cancellations/${requestId}/approve`, { note });
  return data;
}
export async function rejectCancellation(requestId, note) {
  const { data } = await apiClient.patch(`/admin/cancellations/${requestId}/reject`, { note });
  return data;
}

// Vouchers
export async function fetchAdminVouchers() {
  const { data } = await apiClient.get('/admin/vouchers');
  return data;
}
export async function createVoucher(payload) {
  const { data } = await apiClient.post('/admin/vouchers', payload);
  return data;
}
export async function updateVoucher(voucherId, payload) {
  const { data } = await apiClient.patch(`/admin/vouchers/${voucherId}`, payload);
  return data;
}
export async function deleteVoucher(voucherId) {
  const { data } = await apiClient.delete(`/admin/vouchers/${voucherId}`);
  return data;
}

// QR Codes
export async function fetchAdminQRCodes() {
  const { data } = await apiClient.get('/admin/qr');
  return data;
}
export async function generateQRCode(payload) {
  const { data } = await apiClient.post('/admin/qr/generate', payload);
  return data;
}
export async function deactivateQRCode(qrId) {
  const { data } = await apiClient.patch(`/admin/qr/${qrId}/deactivate`);
  return data;
}

// Menu Image & Optional 3D/AR Model Uploads
export async function uploadMenuImage(file) {
  const formData = new FormData();
  formData.append('file', file);
  const { data } = await apiClient.post('/admin/uploads/menu-image', formData, {
    headers: { 'Content-Type': 'multipart/form-data' },
  });
  return data;
}
export async function deleteUploadedMenuImage(imageId) {
  const { data } = await apiClient.delete(`/admin/uploads/menu-image/${imageId}`);
  return data;
}
export async function uploadMenuModel(file) {
  const formData = new FormData();
  formData.append('file', file);
  const { data } = await apiClient.post('/admin/uploads/menu-model', formData, {
    headers: { 'Content-Type': 'multipart/form-data' },
    timeout: 60000,
  });
  return data;
}
export async function deleteUploadedMenuModel(modelId) {
  const { data } = await apiClient.delete(`/admin/uploads/menu-model/${modelId}`);
  return data;
}

// Activity / Audit Logs
export async function fetchActivityLogs(params = {}) {
  const { data } = await apiClient.get('/admin/activity', { params });
  return data;
}

// Customer Reviews, Food Ratings & AI Chat Feedback
export async function fetchFeedbackSummary(feedbackType) {
  const { data } = await apiClient.get('/admin/feedback', {
    params: feedbackType ? { feedback_type: feedbackType } : undefined,
  });
  return data;
}

// Home Screen Hero Banners / Promotional Posters
export async function fetchAllBanners() {
  const { data } = await apiClient.get('/admin/banners');
  return data;
}
export async function createBanner(payload) {
  const { data } = await apiClient.post('/admin/banners', payload);
  return data;
}
export async function updateBanner(bannerId, payload) {
  const { data } = await apiClient.patch(`/admin/banners/${bannerId}`, payload);
  return data;
}
export async function deleteBanner(bannerId) {
  const { data } = await apiClient.delete(`/admin/banners/${bannerId}`);
  return data;
}

// Bulk Item Sale (%)
export async function applyBulkSale(payload) {
  const { data } = await apiClient.post('/menu/bulk-sale', payload);
  return data;
}

// Exclusive Combo Deals
export async function fetchAllDeals() {
  const { data } = await apiClient.get('/admin/deals');
  return data;
}
export async function createDeal(payload) {
  const { data } = await apiClient.post('/admin/deals', payload);
  return data;
}
export async function updateDeal(dealId, payload) {
  const { data } = await apiClient.patch(`/admin/deals/${dealId}`, payload);
  return data;
}
export async function deleteDeal(dealId) {
  const { data } = await apiClient.delete(`/admin/deals/${dealId}`);
  return data;
}

// Report History & Admin AI Report Analyst Chat
export async function fetchReportHistory(limit = 20) {
  const { data } = await apiClient.get('/reports/history', { params: { limit } });
  return data;
}
export async function fetchAnalystChat(sessionId = 'default-admin-analyst') {
  const { data } = await apiClient.get('/reports/analyst-chat', {
    params: { session_id: sessionId },
  });
  return data;
}
export async function askReportAnalyst({ question, period = 'monthly', session_id = 'default-admin-analyst' }) {
  const { data } = await apiClient.post(
    '/reports/analyst-chat',
    { question, period, session_id },
    { timeout: 45000 },
  );
  return data;
}
export async function changeAdminPassword(payload) {
  const { data } = await apiClient.post('/auth/change-password', payload);
  return data;
}

// Official Branded PDF Sales Reports
export async function downloadSalesReportPdf(period = 'monthly', includeAi = true) {
  let response;
  try {
    response = await apiClient.get('/reports/export/pdf', {
      params: { period, include_ai: includeAi },
      responseType: 'blob',
      timeout: 60000,
    });
  } catch (err) {
    // Unwrap JSON error payloads when responseType is 'blob'
    if (err?.response?.data instanceof Blob) {
      try {
        const text = await err.response.data.text();
        const parsed = JSON.parse(text);
        if (parsed?.detail) {
          throw new Error(parsed.detail);
        }
      } catch (parseErr) {
        if (parseErr instanceof Error && parseErr.message && parseErr.name === 'Error') {
          throw parseErr;
        }
      }
    }
    throw err;
  }
  const disposition = response.headers?.['content-disposition'] || '';
  const match = disposition.match(/filename="?([^"]+)"?/i);
  const filename = match ? match[1] : `orderyar-sales-report-${period}.pdf`;
  const url = URL.createObjectURL(new Blob([response.data], { type: 'application/pdf' }));
  const link = document.createElement('a');
  link.href = url;
  link.download = filename;
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
  URL.revokeObjectURL(url);
  return filename;
}

// Homepage Promo Video (single active video)
export async function fetchAdminPromoVideo() {
  const { data } = await apiClient.get('/admin/promo-video');
  return data;
}
export async function saveAdminPromoVideo(payload) {
  const { data } = await apiClient.put('/admin/promo-video', payload);
  return data;
}
export async function deleteAdminPromoVideo() {
  const { data } = await apiClient.delete('/admin/promo-video');
  return data;
}
export async function uploadPromoVideoFile(file) {
  const formData = new FormData();
  formData.append('file', file);
  const { data } = await apiClient.post('/admin/uploads/promo-video', formData, {
    headers: { 'Content-Type': 'multipart/form-data' },
    timeout: 90000,
  });
  return data;
}

// Delivery Heatmap & Zone Analytics
export async function fetchDeliveryHeatmap(days = 30) {
  const { data } = await apiClient.get('/reports/delivery-heatmap', { params: { days } });
  return data;
}

// Customer Marketing & Loyalty Notification Broadcasts
export async function broadcastNotification(payload) {
  const { data } = await apiClient.post('/admin/notifications/broadcast', payload);
  return data;
}
export async function fetchNotificationCampaigns() {
  const { data } = await apiClient.get('/admin/notifications/campaigns');
  return data;
}
