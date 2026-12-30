import { useCallback, useEffect, useMemo, useState } from 'react';
import { RefreshCw, Save, Search } from 'lucide-react';
import { fetchInventory, updateStock } from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import { TableSkeletonRows } from '../components/common/Skeleton.jsx';
import { ErrorBanner } from '../components/common/StatusAndErrors.jsx';
import { useToast } from '../context/ToastContext.jsx';
import { extractApiError, formatDateTime, formatPKR } from '../utils/formatters.js';

export default function InventoryPage() {
  const toast = useToast();
  const [records, setRecords] = useState([]);
  const [filter, setFilter] = useState('all');
  const [search, setSearch] = useState('');
  const [drafts, setDrafts] = useState({});
  const [savingId, setSavingId] = useState('');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const list = await fetchInventory();
      setRecords(list);
      const next = {};
      for (const r of list) next[r.menu_item_id] = { stock_quantity: String(r.stock_quantity), low_stock_threshold: String(r.low_stock_threshold) };
      setDrafts(next);
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  const visible = useMemo(() => {
    return records.filter((rec) => {
      if (filter === 'low' && !rec.is_low_stock) return false;
      if (filter === 'out' && !rec.is_out_of_stock) return false;
      if (search.trim()) {
        return (rec.menu_item_name || '').toLowerCase().includes(search.trim().toLowerCase());
      }
      return true;
    });
  }, [records, filter, search]);

  const handleSave = async (rec) => {
    const draft = drafts[rec.menu_item_id];
    const qty = Number(draft.stock_quantity);
    const threshold = Number(draft.low_stock_threshold);
    if (!Number.isInteger(qty) || qty < 0 || !Number.isInteger(threshold) || threshold < 0) {
      toast.error('Quantities must be non-negative integers.');
      return;
    }
    setSavingId(rec.menu_item_id);
    try {
      const updated = await updateStock(rec.menu_item_id, { stock_quantity: qty, low_stock_threshold: threshold });
      setRecords((prev) => prev.map((r) => (r.menu_item_id === rec.menu_item_id ? updated : r)));
      toast.success(`Updated stock for ${rec.menu_item_name}.`);
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setSavingId('');
    }
  };

  const adjustQuick = async (rec, nextQty) => {
    const clamped = Math.max(0, nextQty);
    const threshold = Number(drafts[rec.menu_item_id]?.low_stock_threshold ?? rec.low_stock_threshold);
    setSavingId(rec.menu_item_id);
    try {
      const updated = await updateStock(rec.menu_item_id, { stock_quantity: clamped, low_stock_threshold: threshold });
      setRecords((prev) => prev.map((r) => (r.menu_item_id === rec.menu_item_id ? updated : r)));
      setDrafts((p) => ({ ...p, [rec.menu_item_id]: { stock_quantity: String(updated.stock_quantity), low_stock_threshold: String(updated.low_stock_threshold) } }));
      toast.success(`${rec.menu_item_name} stock set to ${clamped}.`);
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setSavingId('');
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-bold">Inventory Management</h1>
          <p className="text-sm text-[#6E6259]">Live MongoDB stock tracking. Negative quantities are blocked.</p>
        </div>
        <Button variant="outline" size="sm" loading={loading} onClick={load}><RefreshCw className="h-3.5 w-3.5" /> Refresh</Button>
      </div>
      {error && <ErrorBanner message={error} onRetry={load} />}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="flex gap-2">
          {[['all', `All (${records.length})`], ['low', `Low Stock (${records.filter((r) => r.is_low_stock).length})`], ['out', `Out of Stock (${records.filter((r) => r.is_out_of_stock).length})`]].map(([key, label]) => (
            <button key={key} type="button" onClick={() => setFilter(key)} className={`rounded-xl px-3.5 py-1.5 text-xs font-semibold border ${filter === key ? 'bg-[#1B1714] text-white border-[#1B1714]' : 'bg-white text-[#5A4F47] border-[#E6DFD5]'}`}>{label}</button>
          ))}
        </div>
        <div className="relative w-60">
          <Search className="absolute left-3 top-1/2 -translate-y-1/2 h-4 w-4 text-[#6E6259]" />
          <input value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Search stock item..." className="w-full rounded-xl border border-[#E6DFD5] bg-white py-1.5 pl-9 pr-3 text-sm" />
        </div>
      </div>
      <div className="rounded-2xl border border-[#E6DFD5] bg-white overflow-x-auto">
        <table className="w-full text-sm">
          <thead className="bg-[#FAF8F5] text-left text-xs font-semibold text-[#6E6259]">
            <tr><th className="px-5 py-3">Item</th><th className="px-5 py-3">Status</th><th className="px-5 py-3">Stock Qty</th><th className="px-5 py-3">Alert At</th><th className="px-5 py-3">Updated</th><th className="px-5 py-3 text-right">Save</th></tr>
          </thead>
          <tbody className="divide-y divide-[#EFEAE2]">
            {loading && records.length === 0 ? <TableSkeletonRows rows={6} cols={6} /> : visible.map((rec) => {
              const d = drafts[rec.menu_item_id] || { stock_quantity: String(rec.stock_quantity), low_stock_threshold: String(rec.low_stock_threshold) };
              const dirty = Number(d.stock_quantity) !== rec.stock_quantity || Number(d.low_stock_threshold) !== rec.low_stock_threshold;
              return (
                <tr key={rec.id}>
                  <td className="px-5 py-3"><p className="font-semibold">{rec.menu_item_name}</p><p className="text-xs text-[#6E6259]">{formatPKR(rec.menu_item_price)}</p></td>
                  <td className="px-5 py-3">
                    {rec.is_out_of_stock ? <span className="rounded-full bg-red-50 border border-red-200 px-2.5 py-0.5 text-xs font-semibold text-red-700">Out of Stock</span>
                      : rec.is_low_stock ? <span className="rounded-full bg-[#FFF5E5] border border-[#F0D3A0] px-2.5 py-0.5 text-xs font-semibold text-[#B36B08]">Low Stock</span>
                      : <span className="rounded-full bg-[#E9F5EE] border border-[#B8DEC8] px-2.5 py-0.5 text-xs font-semibold text-[#235D3F]">In Stock</span>}
                  </td>
                  <td className="px-5 py-3">
                    <div className="flex flex-wrap items-center gap-1.5">
                      <input type="number" min="0" value={d.stock_quantity} onChange={(e) => setDrafts((p) => ({ ...p, [rec.menu_item_id]: { ...d, stock_quantity: e.target.value } }))} className="w-20 rounded-lg border border-[#E6DFD5] px-2.5 py-1.5 font-semibold" />
                      <button type="button" disabled={savingId === rec.menu_item_id} onClick={() => adjustQuick(rec, rec.stock_quantity + 10)} className="rounded-md border border-[#E6DFD5] bg-[#FAF8F5] px-1.5 py-1 text-[11px] font-semibold text-[#235D3F] hover:bg-[#E9F5EE]">+10</button>
                      <button type="button" disabled={savingId === rec.menu_item_id} onClick={() => adjustQuick(rec, rec.stock_quantity + 25)} className="rounded-md border border-[#E6DFD5] bg-[#FAF8F5] px-1.5 py-1 text-[11px] font-semibold text-[#235D3F] hover:bg-[#E9F5EE]">+25</button>
                      <button type="button" disabled={savingId === rec.menu_item_id || rec.stock_quantity === 0} onClick={() => adjustQuick(rec, 0)} className="rounded-md border border-[#E6DFD5] bg-[#FAF8F5] px-1.5 py-1 text-[11px] font-semibold text-red-700 hover:bg-red-50 disabled:opacity-40">0</button>
                    </div>
                  </td>
                  <td className="px-5 py-3"><input type="number" min="0" value={d.low_stock_threshold} onChange={(e) => setDrafts((p) => ({ ...p, [rec.menu_item_id]: { ...d, low_stock_threshold: e.target.value } }))} className="w-24 rounded-lg border border-[#E6DFD5] px-2.5 py-1.5" /></td>
                  <td className="px-5 py-3 text-xs text-[#6E6259]">{formatDateTime(rec.updated_at)}</td>
                  <td className="px-5 py-3 text-right"><Button size="sm" variant={dirty ? 'primary' : 'outline'} disabled={!dirty} loading={savingId === rec.menu_item_id} onClick={() => handleSave(rec)}><Save className="h-3.5 w-3.5" /> Update</Button></td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
    </div>
  );
}
