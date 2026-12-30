import { useCallback, useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { ArrowLeft, ArrowRight, Printer, RefreshCw, ShieldAlert } from 'lucide-react';
import { fetchOrderByRef, updateOrderStatus } from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import { ErrorBanner, OrderStatusBadge } from '../components/common/StatusAndErrors.jsx';
import { useToast } from '../context/ToastContext.jsx';
import {
  extractApiError,
  formatDateTime,
  formatPKR,
  formatTime,
  PAYMENT_METHOD_LABELS,
} from '../utils/formatters.js';

const NEXT_STATUS = {
  Pending: 'Preparing',
  Preparing: 'Ready',
  Ready: 'Completed',
  Completed: null,
  Cancelled: null,
};

const ORDER_TYPE_LABEL = {
  dine_in: 'Dine-in',
  takeaway: 'Takeaway',
  delivery: 'Delivery',
};

export default function OrderDetailPage() {
  const { orderRef } = useParams();
  const toast = useToast();
  const [order, setOrder] = useState(null);
  const [loading, setLoading] = useState(true);
  const [advancing, setAdvancing] = useState(false);
  const [error, setError] = useState('');

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const data = await fetchOrderByRef(orderRef);
      setOrder(data);
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setLoading(false);
    }
  }, [orderRef]);

  useEffect(() => {
    load();
  }, [load]);

  const handleAdvance = async (nextStatus) => {
    if (!order) return;
    setAdvancing(true);
    try {
      const updated = await updateOrderStatus(order.id, {
        status: nextStatus,
        note: `Updated by admin to ${nextStatus}`,
      });
      setOrder(updated);
      toast.success(`${updated.order_number} moved to ${updated.status}.`);
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setAdvancing(false);
    }
  };

  if (loading) {
    return <div className="h-72 rounded-2xl border border-[#E6DFD5] bg-white animate-pulse" />;
  }

  if (error || !order) {
    return (
      <div className="space-y-4">
        <Link to="/orders" className="inline-flex items-center gap-1.5 text-sm font-medium text-[#6E6259] hover:text-[#C84B28]">
          <ArrowLeft className="h-4 w-4" /> Back to Orders
        </Link>
        <ErrorBanner message={error || 'Order not found.'} onRetry={load} />
      </div>
    );
  }

  const next = NEXT_STATUS[order.status];

  return (
    <div className="space-y-6 max-w-4xl print-receipt">
      <div className="flex flex-wrap items-start justify-between gap-4">
        <div>
          <Link to="/orders" className="no-print inline-flex items-center gap-1.5 text-sm font-medium text-[#6E6259] hover:text-[#C84B28]">
            <ArrowLeft className="h-4 w-4" /> Back to Orders
          </Link>
          <div className="mt-2 flex flex-wrap items-center gap-2.5">
            <h1 className="text-2xl font-bold text-[#1F1A17]">{order.order_number}</h1>
            <OrderStatusBadge status={order.status} />
            <span className="rounded-full bg-[#F3ECE1] px-2.5 py-0.5 text-xs font-semibold text-[#5A4F47]">
              {ORDER_TYPE_LABEL[order.order_type] || order.order_type}
              {order.table_number ? ` · Table ${order.table_number}` : ''}
            </span>
          </div>
          <p className="text-xs text-[#6E6259] mt-1">Placed {formatDateTime(order.created_at)}</p>
        </div>

        <div className="no-print flex flex-wrap items-center gap-2">
          <Button variant="outline" size="sm" onClick={() => window.print()}>
            <Printer className="h-3.5 w-3.5" /> Print Receipt / KOT
          </Button>
          <Button variant="outline" size="sm" onClick={load}>
            <RefreshCw className="h-3.5 w-3.5" /> Refresh
          </Button>
          {next && (
            <Button size="sm" loading={advancing} onClick={() => handleAdvance(next)}>
              Mark as {next}
              <ArrowRight className="h-3.5 w-3.5" />
            </Button>
          )}
        </div>
      </div>

      {order.cancellation_status && order.cancellation_status !== 'No Request' && (
        <div className="flex flex-wrap items-center justify-between gap-3 rounded-2xl border border-[#F0D3A0] bg-[#FFF5E5] px-5 py-3 text-sm text-[#7A4B06]">
          <span className="inline-flex items-center gap-2">
            <ShieldAlert className="h-4 w-4" />
            Cancellation status: <strong>{order.cancellation_status}</strong>
          </span>
          <Link to="/cancellations" className="text-xs font-bold underline hover:text-[#C84B28]">
            Manage in Cancellation Requests →
          </Link>
        </div>
      )}

      <div className="grid gap-6 md:grid-cols-12">
        <div className="md:col-span-7 space-y-5">
          <div className="rounded-2xl border border-[#E6DFD5] bg-white overflow-hidden">
            <div className="px-5 py-4 border-b border-[#EFEAE2]">
              <h2 className="text-sm font-bold text-[#1F1A17]">Verified Ordered Items</h2>
            </div>
            <div className="divide-y divide-[#EFEAE2]">
              {order.items.map((item) => (
                <div key={item.menu_item_id} className="px-5 py-3 flex items-start justify-between gap-4 text-sm">
                  <div>
                    <p className="font-semibold text-[#1F1A17]">
                      {item.quantity} × {item.name}
                    </p>
                    <p className="text-xs text-[#6E6259]">{formatPKR(item.unit_price)} each</p>
                    {Array.isArray(item.selected_addons) && item.selected_addons.length > 0 && (
                      <div className="mt-1 flex flex-wrap gap-1">
                        {item.selected_addons.map((addon, aIdx) => (
                          <span
                            key={aIdx}
                            className="inline-block rounded-md bg-[#FAF3E8] border border-[#EFEAE2] px-1.5 py-0.5 text-[11px] font-medium text-[#5A4F47]"
                          >
                            + {addon.option_name}
                            {Number(addon.extra_price) > 0 ? ` (${formatPKR(addon.extra_price)})` : ''}
                          </span>
                        ))}
                      </div>
                    )}
                    {item.notes && (
                      <p className="mt-1 inline-block rounded-lg bg-[#FCECE7] px-2 py-0.5 text-xs font-medium text-[#A93B1D]">
                        Note: {item.notes}
                      </p>
                    )}
                  </div>
                  <span className="font-bold text-[#1F1A17] shrink-0">{formatPKR(item.line_total)}</span>
                </div>
              ))}
            </div>
            <div className="border-t border-[#EFEAE2] bg-[#FAF8F5] px-5 py-4 space-y-1.5 text-sm">
              <div className="flex justify-between text-[#5A4F47]">
                <span>Subtotal</span>
                <span className="font-semibold">{formatPKR(order.subtotal)}</span>
              </div>
              {Number(order.delivery_fee) > 0 && (
                <div className="flex justify-between text-[#5A4F47]">
                  <span>Delivery Fee</span>
                  <span className="font-semibold">{formatPKR(order.delivery_fee)}</span>
                </div>
              )}
              <div className="flex justify-between text-[#5A4F47]">
                <span>Tax</span>
                <span className="font-semibold">{formatPKR(order.tax_amount)}</span>
              </div>
              {Number(order.discount_amount) > 0 && (
                <div className="flex justify-between text-[#2E6F4E]">
                  <span>Discount {order.voucher_code ? `(${order.voucher_code})` : ''}</span>
                  <span className="font-semibold">−{formatPKR(order.discount_amount)}</span>
                </div>
              )}
              <div className="flex justify-between font-bold text-base pt-1 border-t border-[#E6DFD5]">
                <span>Total</span>
                <span className="text-[#C84B28]">{formatPKR(order.total)}</span>
              </div>
            </div>
          </div>

          {order.notes && (
            <div className="rounded-2xl border border-[#F0D3A0] bg-[#FFF5E5]/70 px-5 py-4 text-sm text-[#7A4B06]">
              <strong>Order Instructions:</strong> {order.notes}
            </div>
          )}
        </div>

        <div className="md:col-span-5 space-y-5">
          <div className="rounded-2xl border border-[#E6DFD5] bg-white p-5 space-y-2 text-sm">
            <h2 className="text-sm font-bold text-[#1F1A17] mb-2">Customer Information</h2>
            <p className="font-semibold text-[#1F1A17]">{order.customer?.name}</p>
            <p className="text-[#6E6259]">{order.customer?.email || 'No email'}</p>
            <p className="text-[#6E6259]">{order.customer?.phone || 'No phone'}</p>
            <div className="pt-2 mt-2 border-t border-[#EFEAE2] text-xs space-y-1 text-[#5A4F47]">
              <p><strong>Payment:</strong> {PAYMENT_METHOD_LABELS[order.payment_status] || order.payment_status}</p>
              <p>
                <strong>Source:</strong>{' '}
                {order.source === 'ai_agent'
                  ? 'Gemini AI Assistant'
                  : order.source === 'qr'
                  ? 'QR Table Ordering'
                  : 'Cart Checkout'}
              </p>
              <p><strong>Order Type:</strong> {ORDER_TYPE_LABEL[order.order_type] || order.order_type}</p>
              {order.table_number && <p><strong>Table #:</strong> {order.table_number}</p>}
            </div>
          </div>

          <div className="rounded-2xl border border-[#E6DFD5] bg-white p-5 space-y-3">
            <h2 className="text-sm font-bold text-[#1F1A17]">Status Timeline</h2>
            <ul className="space-y-2.5 text-xs">
              {(order.status_history || []).map((entry, idx) => (
                <li key={idx} className="flex items-start justify-between gap-2">
                  <div>
                    <span className="font-bold text-[#1F1A17]">{entry.status}</span>
                    {entry.note && <p className="text-[#6E6259]">{entry.note}</p>}
                  </div>
                  <span className="text-[#6E6259] shrink-0">{formatTime(entry.changed_at)}</span>
                </li>
              ))}
            </ul>
          </div>
        </div>
      </div>
    </div>
  );
}
