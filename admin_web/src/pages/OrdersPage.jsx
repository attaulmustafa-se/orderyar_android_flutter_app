import { useCallback, useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { ArrowRight, Download, Eye, RefreshCw, Search } from 'lucide-react';
import { fetchAllOrders, updateOrderStatus } from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import Dialog from '../components/common/Dialog.jsx';
import { TableSkeletonRows } from '../components/common/Skeleton.jsx';
import { ErrorBanner, OrderStatusBadge } from '../components/common/StatusAndErrors.jsx';
import { useToast } from '../context/ToastContext.jsx';
import { downloadCsv } from '../utils/exportCsv.js';
import { extractApiError, formatDateTime, formatPKR, formatTime, PAYMENT_METHOD_LABELS } from '../utils/formatters.js';

const TABS = ['All', 'Pending', 'Preparing', 'Ready', 'Completed', 'Cancelled'];
const NEXT = { Pending: 'Preparing', Preparing: 'Ready', Ready: 'Completed', Completed: null, Cancelled: null };

export default function OrdersPage() {
  const toast = useToast();
  const [filter, setFilter] = useState('All');
  const [sourceFilter, setSourceFilter] = useState('all');
  const [search, setSearch] = useState('');
  const [orders, setOrders] = useState([]);
  const [selected, setSelected] = useState(null);
  const [advancingId, setAdvancingId] = useState('');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  const load = useCallback(async (silent = false) => {
    if (!silent) setLoading(true);
    setError('');
    try {
      const list = await fetchAllOrders({ status: filter === 'All' ? undefined : filter });
      setOrders(list);
      setSelected((prev) => (prev ? list.find((o) => o.id === prev.id) || prev : null));
    } catch (err) {
      if (!silent) setError(extractApiError(err));
    } finally {
      if (!silent) setLoading(false);
    }
  }, [filter]);

  useEffect(() => { load(false); }, [load]);
  useEffect(() => {
    const id = window.setInterval(() => load(true), 10000);
    return () => window.clearInterval(id);
  }, [load]);

  const visibleOrders = useMemo(() => {
    return orders.filter((o) => {
      if (sourceFilter !== 'all' && o.source !== sourceFilter) return false;
      if (!search.trim()) return true;
      const q = search.trim().toLowerCase();
      return (
        o.order_number.toLowerCase().includes(q) ||
        (o.customer?.name || '').toLowerCase().includes(q) ||
        (o.customer?.email || '').toLowerCase().includes(q)
      );
    });
  }, [orders, sourceFilter, search]);

  const advance = async (order, next) => {
    setAdvancingId(order.id);
    try {
      const updated = await updateOrderStatus(order.id, { status: next, note: `Admin updated to ${next}` });
      setOrders((prev) => (filter !== 'All' && filter !== updated.status ? prev.filter((o) => o.id !== order.id) : prev.map((o) => (o.id === order.id ? updated : o))));
      setSelected((prev) => (prev?.id === order.id ? updated : prev));
      toast.success(`${order.order_number} → ${next}`);
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setAdvancingId('');
    }
  };

  const exportOrdersCsv = () => {
    downloadCsv(
      `orderyar-orders-${new Date().toISOString().slice(0, 10)}.csv`,
      ['Order #', 'Date', 'Customer', 'Email', 'Source', 'Type', 'Table', 'Total (PKR)', 'Status'],
      visibleOrders.map((o) => [
        o.order_number,
        formatDateTime(o.created_at),
        o.customer?.name || '',
        o.customer?.email || '',
        o.source || '',
        o.order_type || '',
        o.table_number || '',
        o.total,
        o.status,
      ])
    );
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-bold">Order Management</h1>
          <p className="text-sm text-[#6E6259]">Pending → Preparing → Ready → Completed (auto-refreshes every 10s).</p>
        </div>
        <div className="flex items-center gap-2">
          <Button variant="outline" size="sm" disabled={visibleOrders.length === 0} onClick={exportOrdersCsv}><Download className="h-3.5 w-3.5" /> Export CSV</Button>
          <Button variant="outline" size="sm" loading={loading} onClick={() => load(false)}><RefreshCw className="h-3.5 w-3.5" /> Refresh</Button>
        </div>
      </div>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="flex flex-wrap gap-2">
          {TABS.map((t) => (
            <button key={t} type="button" onClick={() => setFilter(t)} className={`rounded-xl px-4 py-2 text-xs font-semibold border ${filter === t ? 'bg-[#1B1714] text-white border-[#1B1714]' : 'bg-white border-[#E6DFD5] text-[#5A4F47]'}`}>{t}</button>
          ))}
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <select
            value={sourceFilter}
            onChange={(e) => setSourceFilter(e.target.value)}
            aria-label="Filter by order source"
            className="rounded-xl border border-[#E6DFD5] bg-white px-3 py-1.5 text-xs font-semibold text-[#1F1A17]"
          >
            <option value="all">All Sources</option>
            <option value="ai_agent">AI Assistant</option>
            <option value="qr">QR Ordering</option>
            <option value="cart">Cart Checkout</option>
          </select>
          <div className="relative w-64">
            <Search className="absolute left-3 top-1/2 -translate-y-1/2 h-4 w-4 text-[#6E6259]" />
            <input value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Search ORD-... or customer" className="w-full rounded-xl border border-[#E6DFD5] bg-white py-1.5 pl-9 pr-3 text-sm" />
          </div>
        </div>
      </div>
      {error && <ErrorBanner message={error} onRetry={() => load(false)} />}
      <div className="rounded-2xl border border-[#E6DFD5] bg-white overflow-x-auto">
        <table className="w-full text-sm">
          <thead className="bg-[#FAF8F5] text-left text-xs font-semibold text-[#6E6259]">
            <tr><th className="px-5 py-3">Order #</th><th className="px-5 py-3">Customer</th><th className="px-5 py-3">Source</th><th className="px-5 py-3">Total</th><th className="px-5 py-3">Status</th><th className="px-5 py-3 text-right">Actions</th></tr>
          </thead>
          <tbody className="divide-y divide-[#EFEAE2]">
            {loading && orders.length === 0 ? <TableSkeletonRows rows={6} cols={6} /> : visibleOrders.map((o) => {
              const next = NEXT[o.status];
              return (
                <tr key={o.id}>
                  <td className="px-5 py-3"><Link to={`/orders/${o.order_number}`} className="font-semibold hover:text-[#C84B28] hover:underline">{o.order_number}</Link><p className="text-[11px] text-[#6E6259]">{formatDateTime(o.created_at)}</p></td>
                  <td className="px-5 py-3">{o.customer?.name}</td>
                  <td className="px-5 py-3">
                    <span className={`inline-flex items-center rounded-full px-2.5 py-0.5 text-[11px] font-semibold ${o.source === 'ai_agent' ? 'bg-[#FCECE7] text-[#C84B28]' : o.source === 'qr' ? 'bg-[#E9F5EE] text-[#2E6F4E]' : 'bg-[#F3ECE1] text-[#5A4F47]'}`}>
                      {o.source === 'ai_agent' ? 'AI Assistant' : o.source === 'qr' ? `QR${o.table_number ? ` · T${o.table_number}` : ''}` : 'Cart'}
                    </span>
                  </td>
                  <td className="px-5 py-3 font-semibold">{formatPKR(o.total)}</td>
                  <td className="px-5 py-3"><OrderStatusBadge status={o.status} /></td>
                  <td className="px-5 py-3 text-right">
                    <div className="inline-flex gap-2">
                      <Link to={`/orders/${o.order_number}`}>
                        <Button variant="outline" size="sm"><Eye className="h-3.5 w-3.5" /> Details</Button>
                      </Link>
                      {next && <Button size="sm" loading={advancingId === o.id} onClick={() => advance(o, next)}>{next}<ArrowRight className="h-3.5 w-3.5" /></Button>}
                    </div>
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
      <Dialog open={Boolean(selected)} onClose={() => setSelected(null)} title={selected?.order_number || ''} footer={selected && <><Button variant="ghost" onClick={() => setSelected(null)}>Close</Button>{NEXT[selected.status] && <Button loading={advancingId === selected.id} onClick={() => advance(selected, NEXT[selected.status])}>Mark {NEXT[selected.status]}</Button>}</>}>
        {selected && (
          <div className="space-y-4 text-sm">
            <div className="flex justify-between items-center"><span>{selected.customer?.name}</span><OrderStatusBadge status={selected.status} /></div>
            <div className="divide-y divide-[#EFEAE2] rounded-xl border border-[#EFEAE2] px-4">
              {selected.items.map((i) => <div key={i.menu_item_id} className="py-2 flex justify-between"><span>{i.quantity} × {i.name}</span><span className="font-semibold">{formatPKR(i.line_total)}</span></div>)}
            </div>
            <div className="flex justify-between font-bold"><span>Total ({PAYMENT_METHOD_LABELS[selected.payment_status] || selected.payment_status})</span><span className="text-[#C84B28]">{formatPKR(selected.total)}</span></div>
            <ul className="space-y-1.5 rounded-xl bg-[#FAF8F5] p-3 text-xs">
              {(selected.status_history || []).map((h, idx) => <li key={idx} className="flex justify-between"><span><strong>{h.status}</strong> — {h.note}</span><span>{formatTime(h.changed_at)}</span></li>)}
            </ul>
          </div>
        )}
      </Dialog>
    </div>
  );
}
