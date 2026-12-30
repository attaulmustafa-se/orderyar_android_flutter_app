import { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { CheckCircle2, RefreshCw, ShieldAlert, XCircle } from 'lucide-react';
import {
  approveCancellation,
  fetchCancellationRequests,
  rejectCancellation,
} from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import Dialog from '../components/common/Dialog.jsx';
import { ErrorBanner, OrderStatusBadge } from '../components/common/StatusAndErrors.jsx';
import { useToast } from '../context/ToastContext.jsx';
import { extractApiError, formatDateTime, formatPKR } from '../utils/formatters.js';

const TABS = ['Pending Approval', 'Approved', 'Rejected', 'All'];

const REQ_BADGE = {
  'Pending Approval': 'bg-[#FFF5E5] text-[#B36B08] border-[#F0D3A0]',
  Approved: 'bg-[#E9F5EE] text-[#235D3F] border-[#B8DEC8]',
  Rejected: 'bg-red-50 text-red-700 border-red-200',
};

export default function CancellationsPage() {
  const toast = useToast();
  const [filter, setFilter] = useState('Pending Approval');
  const [requests, setRequests] = useState([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [modal, setModal] = useState(null); // { req, action: 'approve'|'reject' }
  const [note, setNote] = useState('');
  const [submitting, setSubmitting] = useState(false);

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const list = await fetchCancellationRequests(filter === 'All' ? undefined : filter);
      setRequests(list);
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setLoading(false);
    }
  }, [filter]);

  useEffect(() => {
    load();
  }, [load]);

  const confirmDecision = async () => {
    if (!modal) return;
    setSubmitting(true);
    try {
      if (modal.action === 'approve') {
        await approveCancellation(modal.req.id, note.trim() || undefined);
        toast.success(`Cancellation approved for ${modal.req.order_number}. Stock restored once.`);
      } else {
        await rejectCancellation(modal.req.id, note.trim() || undefined);
        toast.info(`Cancellation rejected for ${modal.req.order_number}. Order continues.`);
      }
      setModal(null);
      setNote('');
      load();
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-bold text-[#1F1A17]">Cancellation Requests</h1>
          <p className="text-sm text-[#6E6259]">
            Approve or reject customer cancellation requests. Approving restores inventory exactly once.
          </p>
        </div>
        <Button variant="outline" size="sm" loading={loading} onClick={load}>
          <RefreshCw className="h-3.5 w-3.5" /> Refresh
        </Button>
      </div>

      <div className="flex flex-wrap gap-2">
        {TABS.map((t) => (
          <button
            key={t}
            type="button"
            onClick={() => setFilter(t)}
            className={`rounded-xl px-4 py-2 text-xs font-semibold border transition-colors ${
              filter === t
                ? 'bg-[#1B1714] text-white border-[#1B1714]'
                : 'bg-white border-[#E6DFD5] text-[#5A4F47] hover:bg-[#FAF8F5]'
            }`}
          >
            {t}
          </button>
        ))}
      </div>

      {error && <ErrorBanner message={error} onRetry={load} />}

      {loading ? (
        <div className="h-56 rounded-2xl border border-[#E6DFD5] bg-white animate-pulse" />
      ) : requests.length === 0 ? (
        <div className="rounded-2xl border border-[#E6DFD5] bg-white p-12 text-center">
          <ShieldAlert className="h-10 w-10 text-[#C9BEB2] mx-auto mb-3" />
          <p className="font-semibold text-[#1F1A17]">No cancellation requests</p>
          <p className="text-sm text-[#6E6259] mt-1">
            Requests submitted by customers from Flutter will appear here for review.
          </p>
        </div>
      ) : (
        <div className="rounded-2xl border border-[#E6DFD5] bg-white overflow-x-auto">
          <table className="w-full text-sm">
            <thead className="bg-[#FAF8F5] text-left text-xs font-semibold text-[#6E6259]">
              <tr>
                <th className="px-5 py-3">Order</th>
                <th className="px-5 py-3">Customer</th>
                <th className="px-5 py-3">Amount</th>
                <th className="px-5 py-3">Reason</th>
                <th className="px-5 py-3">Status</th>
                <th className="px-5 py-3 text-right">Actions</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#EFEAE2]">
              {requests.map((r) => (
                <tr key={r.id}>
                  <td className="px-5 py-3.5">
                    <Link
                      to={`/orders/${r.order_number}`}
                      className="font-semibold text-[#1F1A17] hover:text-[#C84B28] hover:underline"
                    >
                      {r.order_number}
                    </Link>
                    <div className="mt-1">
                      <OrderStatusBadge status={r.current_order_status || r.order_status_at_request} />
                    </div>
                  </td>
                  <td className="px-5 py-3.5">
                    <p className="font-medium text-[#1F1A17]">{r.customer_name}</p>
                    <p className="text-xs text-[#6E6259]">{r.customer_email || '—'}</p>
                  </td>
                  <td className="px-5 py-3.5 font-semibold text-[#1F1A17]">
                    {formatPKR(r.order_amount)}
                  </td>
                  <td className="px-5 py-3.5 max-w-xs">
                    <p className="font-medium text-[#1F1A17]">{r.reason}</p>
                    {r.custom_reason && (
                      <p className="text-xs text-[#6E6259] mt-0.5">&ldquo;{r.custom_reason}&rdquo;</p>
                    )}
                    <p className="text-[11px] text-[#9A8E83] mt-0.5">{formatDateTime(r.created_at)}</p>
                  </td>
                  <td className="px-5 py-3.5">
                    <span
                      className={`inline-flex items-center rounded-full border px-2.5 py-0.5 text-xs font-semibold ${
                        REQ_BADGE[r.status] || ''
                      }`}
                    >
                      {r.status}
                    </span>
                    {r.stock_restored && (
                      <p className="text-[11px] text-[#2E6F4E] font-medium mt-1">Stock restored</p>
                    )}
                    {r.reviewed_by_name && (
                      <p className="text-[11px] text-[#6E6259] mt-0.5">
                        by {r.reviewed_by_name}
                      </p>
                    )}
                  </td>
                  <td className="px-5 py-3.5 text-right">
                    {r.status === 'Pending Approval' ? (
                      <div className="inline-flex gap-2">
                        <Button
                          size="sm"
                          onClick={() => {
                            setNote('');
                            setModal({ req: r, action: 'approve' });
                          }}
                        >
                          <CheckCircle2 className="h-3.5 w-3.5" /> Approve
                        </Button>
                        <Button
                          size="sm"
                          variant="outline"
                          onClick={() => {
                            setNote('');
                            setModal({ req: r, action: 'reject' });
                          }}
                        >
                          <XCircle className="h-3.5 w-3.5" /> Reject
                        </Button>
                      </div>
                    ) : (
                      <span className="text-xs text-[#9A8E83]">Processed</span>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}

      <Dialog
        open={Boolean(modal)}
        onClose={() => setModal(null)}
        title={
          modal?.action === 'approve'
            ? `Approve cancellation — ${modal.req.order_number}`
            : `Reject cancellation — ${modal?.req?.order_number || ''}`
        }
        footer={
          <>
            <Button variant="ghost" onClick={() => setModal(null)}>Cancel</Button>
            <Button
              loading={submitting}
              onClick={confirmDecision}
            >
              {modal?.action === 'approve' ? 'Approve & Restore Stock' : 'Reject Request'}
            </Button>
          </>
        }
      >
        {modal && (
          <div className="space-y-3 text-sm">
            <p className="text-[#5A4F47]">
              {modal.action === 'approve'
                ? 'This will mark the order as Cancelled and atomically restore all ordered item quantities back into inventory exactly once.'
                : 'This will reject the request and preserve the order’s current status.'}
            </p>
            <div>
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">
                Admin Note / Reason (optional)
              </label>
              <textarea
                rows={3}
                value={note}
                onChange={(e) => setNote(e.target.value)}
                placeholder={
                  modal.action === 'approve'
                    ? 'e.g. Approved before cooking began'
                    : 'e.g. Food is already on the grill'
                }
                className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2 text-sm focus:border-[#C84B28] focus:outline-none"
              />
            </div>
          </div>
        )}
      </Dialog>
    </div>
  );
}
