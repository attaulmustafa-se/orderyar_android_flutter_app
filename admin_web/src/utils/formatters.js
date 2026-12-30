export function formatPKR(amount) {
  const num = Number(amount ?? 0);
  if (Number.isNaN(num)) return 'Rs. 0';
  return Number.isInteger(num)
    ? `Rs. ${num.toLocaleString('en-PK')}`
    : `Rs. ${num.toLocaleString('en-PK', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
}

export function formatDateTime(isoString) {
  if (!isoString) return '';
  return new Date(isoString).toLocaleString('en-PK', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  });
}

export function formatTime(isoString) {
  if (!isoString) return '';
  return new Date(isoString).toLocaleTimeString('en-PK', {
    hour: '2-digit',
    minute: '2-digit',
  });
}

export function extractApiError(error, fallback = 'Something went wrong. Please try again.') {
  const detail = error?.response?.data?.detail;
  if (typeof detail === 'string') return detail;
  if (Array.isArray(detail) && detail.length > 0) {
    return detail.map((d) => d.msg || String(d)).join(' ');
  }
  if (error?.message === 'Network Error') {
    return 'Unable to reach the Orderyar FastAPI server. Ensure backend is running on port 8000.';
  }
  return error?.message || fallback;
}

export function safeRedirectPath(raw, fallback = '/') {
  if (!raw || typeof raw !== 'string') return fallback;
  const trimmed = raw.trim();
  if (!trimmed.startsWith('/') || trimmed.startsWith('//') || trimmed.includes('\\')) {
    return fallback;
  }
  return trimmed;
}

export const PAYMENT_METHOD_LABELS = {
  Cash_On_Pickup: 'Cash on Pickup',
  Simulated_Paid: 'Simulated Online Pay',
  Simulated_Unpaid: 'Pay Later (Simulated)',
};
