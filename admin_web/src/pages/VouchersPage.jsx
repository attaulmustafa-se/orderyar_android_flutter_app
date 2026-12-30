import { useCallback, useEffect, useState } from 'react';
import { Pencil, Plus, Power, RefreshCw, TicketPercent, Trash2 } from 'lucide-react';
import {
  createVoucher,
  deleteVoucher,
  fetchAdminVouchers,
  updateVoucher,
} from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import Dialog from '../components/common/Dialog.jsx';
import { ErrorBanner } from '../components/common/StatusAndErrors.jsx';
import { useToast } from '../context/ToastContext.jsx';
import { extractApiError, formatDateTime, formatPKR } from '../utils/formatters.js';

const EMPTY = {
  code: '',
  description: '',
  discount_type: 'percentage',
  discount_value: '10',
  min_order_amount: '500',
  max_discount: '300',
  expiry_date: '',
  total_usage_limit: '100',
  per_customer_limit: '1',
  is_active: true,
};

export default function VouchersPage() {
  const toast = useToast();
  const [vouchers, setVouchers] = useState([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [editing, setEditing] = useState(null); // null | 'new' | voucher object
  const [form, setForm] = useState(EMPTY);
  const [saving, setSaving] = useState(false);

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      setVouchers(await fetchAdminVouchers());
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  const openCreate = () => {
    setForm(EMPTY);
    setEditing('new');
  };

  const openEdit = (v) => {
    setForm({
      code: v.code,
      description: v.description,
      discount_type: v.discount_type,
      discount_value: String(v.discount_value),
      min_order_amount: String(v.min_order_amount ?? 0),
      max_discount: v.max_discount != null ? String(v.max_discount) : '',
      expiry_date: v.expiry_date ? v.expiry_date.slice(0, 10) : '',
      total_usage_limit: v.total_usage_limit != null ? String(v.total_usage_limit) : '',
      per_customer_limit: String(v.per_customer_limit ?? 1),
      is_active: Boolean(v.is_active),
    });
    setEditing(v);
  };

  const handleSave = async () => {
    setSaving(true);
    try {
      const payload = {
        description: form.description.trim(),
        discount_type: form.discount_type,
        discount_value: form.discount_type === 'free_delivery' ? 0 : Number(form.discount_value),
        min_order_amount: Number(form.min_order_amount || 0),
        max_discount: form.max_discount ? Number(form.max_discount) : null,
        expiry_date: form.expiry_date ? new Date(`${form.expiry_date}T23:59:59Z`).toISOString() : null,
        total_usage_limit: form.total_usage_limit ? Number(form.total_usage_limit) : null,
        per_customer_limit: Number(form.per_customer_limit || 1),
        is_active: Boolean(form.is_active),
      };
      if (editing === 'new') {
        await createVoucher({ ...payload, code: form.code.trim().toUpperCase() });
        toast.success(`Voucher '${form.code.trim().toUpperCase()}' created.`);
      } else {
        await updateVoucher(editing.id, payload);
        toast.success(`Voucher '${editing.code}' updated.`);
      }
      setEditing(null);
      load();
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setSaving(false);
    }
  };

  const toggleActive = async (v) => {
    try {
      await updateVoucher(v.id, { is_active: !v.is_active });
      toast.success(`${v.code} ${v.is_active ? 'deactivated' : 'activated'}.`);
      load();
    } catch (err) {
      toast.error(extractApiError(err));
    }
  };

  const handleDelete = async (v) => {
    try {
      await deleteVoucher(v.id);
      toast.success(`Deleted unused voucher '${v.code}'.`);
      load();
    } catch (err) {
      toast.error(extractApiError(err));
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-bold text-[#1F1A17]">Voucher & Discount Management</h1>
          <p className="text-sm text-[#6E6259]">
            All discounts, caps, expiry checks, and redemption limits are enforced strictly on the backend.
          </p>
        </div>
        <div className="flex gap-2">
          <Button variant="outline" size="sm" onClick={load}>
            <RefreshCw className="h-3.5 w-3.5" /> Refresh
          </Button>
          <Button size="sm" onClick={openCreate}>
            <Plus className="h-4 w-4" /> New Voucher
          </Button>
        </div>
      </div>

      {error && <ErrorBanner message={error} onRetry={load} />}

      {loading ? (
        <div className="h-56 rounded-2xl border border-[#E6DFD5] bg-white animate-pulse" />
      ) : vouchers.length === 0 ? (
        <div className="rounded-2xl border border-[#E6DFD5] bg-white p-12 text-center">
          <TicketPercent className="h-10 w-10 text-[#C9BEB2] mx-auto mb-3" />
          <p className="font-semibold">No vouchers yet</p>
          <p className="text-sm text-[#6E6259] mt-1">Create percentage, fixed PKR, or free delivery codes.</p>
        </div>
      ) : (
        <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
          {vouchers.map((v) => (
            <div key={v.id} className="rounded-2xl border border-[#E6DFD5] bg-white p-5 flex flex-col justify-between gap-4">
              <div>
                <div className="flex items-start justify-between gap-2">
                  <div>
                    <span className="inline-block rounded-lg bg-[#FCECE7] px-2.5 py-1 text-sm font-extrabold tracking-wide text-[#C84B28]">
                      {v.code}
                    </span>
                    <p className="mt-2 text-sm text-[#5A4F47]">{v.description}</p>
                  </div>
                  <span className={`rounded-full px-2.5 py-0.5 text-[11px] font-semibold ${v.is_active ? 'bg-[#E9F5EE] text-[#2E6F4E]' : 'bg-slate-100 text-slate-600'}`}>
                    {v.is_active ? 'Active' : 'Inactive'}
                  </span>
                </div>
                <div className="mt-4 grid grid-cols-2 gap-2 text-xs text-[#6E6259] bg-[#FAF8F5] rounded-xl p-3">
                  <div>
                    <span className="block text-[#9A8E83]">Offer</span>
                    <strong className="text-[#1F1A17]">
                      {v.discount_type === 'percentage'
                        ? `${v.discount_value}% off`
                        : v.discount_type === 'fixed_pkr'
                        ? `${formatPKR(v.discount_value)} off`
                        : 'Free Delivery'}
                    </strong>
                  </div>
                  <div>
                    <span className="block text-[#9A8E83]">Min Order</span>
                    <strong className="text-[#1F1A17]">{formatPKR(v.min_order_amount)}</strong>
                  </div>
                  <div>
                    <span className="block text-[#9A8E83]">Usage</span>
                    <strong className="text-[#1F1A17]">
                      {v.used_count} / {v.total_usage_limit ?? '∞'}
                    </strong>
                  </div>
                  <div>
                    <span className="block text-[#9A8E83]">Expires</span>
                    <strong className="text-[#1F1A17]">
                      {v.expiry_date ? formatDateTime(v.expiry_date).split(',')[0] : 'Never'}
                    </strong>
                  </div>
                </div>
              </div>

              <div className="flex items-center justify-end gap-2 border-t border-[#EFEAE2] pt-3">
                <Button variant="ghost" size="sm" onClick={() => toggleActive(v)}>
                  <Power className="h-3.5 w-3.5" /> {v.is_active ? 'Pause' : 'Activate'}
                </Button>
                <Button variant="outline" size="sm" onClick={() => openEdit(v)}>
                  <Pencil className="h-3.5 w-3.5" /> Edit
                </Button>
                {v.used_count === 0 && (
                  <Button variant="ghost" size="sm" onClick={() => handleDelete(v)}>
                    <Trash2 className="h-3.5 w-3.5 text-red-600" />
                  </Button>
                )}
              </div>
            </div>
          ))}
        </div>
      )}

      <Dialog
        open={Boolean(editing)}
        onClose={() => setEditing(null)}
        title={editing === 'new' ? 'Create New Voucher' : `Edit ${editing?.code || ''}`}
        footer={
          <>
            <Button variant="ghost" onClick={() => setEditing(null)}>Cancel</Button>
            <Button loading={saving} onClick={handleSave}>Save Voucher</Button>
          </>
        }
      >
        <div className="grid sm:grid-cols-2 gap-3 text-sm">
          {editing === 'new' && (
            <div className="sm:col-span-2">
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Voucher Code</label>
              <input
                value={form.code}
                onChange={(e) => setForm((p) => ({ ...p, code: e.target.value.toUpperCase() }))}
                placeholder="e.g. RAMADAN15"
                className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2 text-sm uppercase"
              />
            </div>
          )}
          <div className="sm:col-span-2">
            <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Description</label>
            <input
              value={form.description}
              onChange={(e) => setForm((p) => ({ ...p, description: e.target.value }))}
              placeholder="15% off on family orders"
              className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2 text-sm"
            />
          </div>
          <div>
            <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Type</label>
            <select
              value={form.discount_type}
              onChange={(e) => setForm((p) => ({ ...p, discount_type: e.target.value }))}
              className="w-full rounded-xl border border-[#E6DFD5] bg-white px-3 py-2 text-sm"
            >
              <option value="percentage">Percentage (%)</option>
              <option value="fixed_pkr">Fixed PKR</option>
              <option value="free_delivery">Free Delivery</option>
            </select>
          </div>
          <div>
            <label className="block text-xs font-semibold text-[#5A4F47] mb-1">
              Value {form.discount_type === 'percentage' ? '(%)' : '(PKR)'}
            </label>
            <input
              type="number"
              min="0"
              disabled={form.discount_type === 'free_delivery'}
              value={form.discount_type === 'free_delivery' ? '0' : form.discount_value}
              onChange={(e) => setForm((p) => ({ ...p, discount_value: e.target.value }))}
              className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2 text-sm disabled:bg-slate-50"
            />
          </div>
          <div>
            <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Min Order (PKR)</label>
            <input
              type="number"
              min="0"
              value={form.min_order_amount}
              onChange={(e) => setForm((p) => ({ ...p, min_order_amount: e.target.value }))}
              className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2 text-sm"
            />
          </div>
          <div>
            <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Max Discount Cap</label>
            <input
              type="number"
              min="0"
              value={form.max_discount}
              onChange={(e) => setForm((p) => ({ ...p, max_discount: e.target.value }))}
              placeholder="Optional"
              className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2 text-sm"
            />
          </div>
          <div>
            <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Total Limit</label>
            <input
              type="number"
              min="1"
              value={form.total_usage_limit}
              onChange={(e) => setForm((p) => ({ ...p, total_usage_limit: e.target.value }))}
              placeholder="Unlimited"
              className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2 text-sm"
            />
          </div>
          <div>
            <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Per Customer Limit</label>
            <input
              type="number"
              min="1"
              value={form.per_customer_limit}
              onChange={(e) => setForm((p) => ({ ...p, per_customer_limit: e.target.value }))}
              className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2 text-sm"
            />
          </div>
          <div className="sm:col-span-2">
            <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Expiry Date</label>
            <input
              type="date"
              value={form.expiry_date}
              onChange={(e) => setForm((p) => ({ ...p, expiry_date: e.target.value }))}
              className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2 text-sm"
            />
          </div>
        </div>
      </Dialog>
    </div>
  );
}
