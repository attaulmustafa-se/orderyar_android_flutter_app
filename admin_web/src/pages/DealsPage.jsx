import { useEffect, useRef, useState } from 'react';
import {
  Eye,
  EyeOff,
  ImagePlus,
  Pencil,
  Percent,
  Plus,
  Save,
  Trash2,
  UploadCloud,
  X,
} from 'lucide-react';
import {
  createDeal,
  deleteDeal,
  fetchAllDeals,
  fetchMenuItems,
  updateDeal,
  uploadMenuImage,
} from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import { ErrorBanner } from '../components/common/StatusAndErrors.jsx';
import { useToast } from '../context/ToastContext.jsx';
import { extractApiError, formatPKR } from '../utils/formatters.js';

const EMPTY = {
  title: '',
  description: '',
  image_url: '',
  deal_price: '',
  display_order: 0,
  is_active: true,
  items: [{ menu_item_id: '', quantity: 1 }],
};

export default function DealsPage() {
  const toast = useToast();
  const fileRef = useRef(null);

  const [deals, setDeals] = useState([]);
  const [menuItems, setMenuItems] = useState([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [showForm, setShowForm] = useState(false);
  const [editingId, setEditingId] = useState(null);
  const [form, setForm] = useState(EMPTY);
  const [uploading, setUploading] = useState(false);
  const [saving, setSaving] = useState(false);

  const load = async () => {
    setLoading(true);
    setError('');
    try {
      const [dealList, menuList] = await Promise.all([fetchAllDeals(), fetchMenuItems()]);
      setDeals(Array.isArray(dealList) ? dealList : []);
      setMenuItems(Array.isArray(menuList) ? menuList : []);
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    load();
  }, []);

  const itemById = Object.fromEntries(menuItems.map((m) => [m.id, m]));
  const computedOriginal = form.items.reduce((sum, row) => {
    const m = itemById[row.menu_item_id];
    const qty = Math.max(1, Number(row.quantity) || 1);
    return sum + (m ? Number(m.price) * qty : 0);
  }, 0);
  const parsedDealPrice = Number(form.deal_price) || 0;
  const savings = Math.max(0, computedOriginal - parsedDealPrice);
  const savingsPct = computedOriginal > 0 ? Math.round((savings / computedOriginal) * 100) : 0;

  const openCreate = () => {
    setEditingId(null);
    setForm({
      ...EMPTY,
      display_order: deals.length,
      items: [{ menu_item_id: menuItems[0]?.id || '', quantity: 1 }],
    });
    setShowForm(true);
  };

  const openEdit = (deal) => {
    setEditingId(deal.id);
    setForm({
      title: deal.title || '',
      description: deal.description || '',
      image_url: deal.image_url || '',
      deal_price: String(deal.deal_price ?? ''),
      display_order: deal.display_order ?? 0,
      is_active: Boolean(deal.is_active),
      items: (deal.items || []).map((i) => ({
        menu_item_id: i.menu_item_id,
        quantity: i.quantity || 1,
      })),
    });
    setShowForm(true);
  };

  const handleUpload = async (file) => {
    if (!file) return;
    setUploading(true);
    try {
      const res = await uploadMenuImage(file);
      setForm((p) => ({ ...p, image_url: res.image_url }));
      toast.success('Deal poster uploaded.');
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setUploading(false);
    }
  };

  const addRow = () => {
    setForm((p) => ({
      ...p,
      items: [...p.items, { menu_item_id: menuItems[0]?.id || '', quantity: 1 }],
    }));
  };

  const updateRow = (idx, patch) => {
    setForm((p) => ({
      ...p,
      items: p.items.map((r, i) => (i === idx ? { ...r, ...patch } : r)),
    }));
  };

  const removeRow = (idx) => {
    setForm((p) => ({
      ...p,
      items: p.items.length > 1 ? p.items.filter((_, i) => i !== idx) : p.items,
    }));
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    const validItems = form.items
      .filter((r) => r.menu_item_id)
      .map((r) => ({ menu_item_id: r.menu_item_id, quantity: Math.max(1, Number(r.quantity) || 1) }));
    if (validItems.length === 0) {
      toast.error('Please pair at least one menu item.');
      return;
    }
    setSaving(true);
    setError('');
    try {
      const payload = {
        title: form.title.trim(),
        description: form.description.trim(),
        image_url: form.image_url.trim() || null,
        deal_price: Number(form.deal_price),
        display_order: Number(form.display_order) || 0,
        is_active: Boolean(form.is_active),
        items: validItems,
      };
      if (editingId) {
        await updateDeal(editingId, payload);
        toast.success('Deal updated.');
      } else {
        await createDeal(payload);
        toast.success('Exclusive deal created and live in the app!');
      }
      setShowForm(false);
      setEditingId(null);
      await load();
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setSaving(false);
    }
  };

  const handleToggle = async (deal) => {
    try {
      await updateDeal(deal.id, { is_active: !deal.is_active });
      toast.success(deal.is_active ? 'Deal hidden from app.' : 'Deal is now live!');
      await load();
    } catch (err) {
      toast.error(extractApiError(err));
    }
  };

  const handleDelete = async (deal) => {
    if (!window.confirm(`Delete deal "${deal.title}"?`)) return;
    try {
      await deleteDeal(deal.id);
      toast.success('Deal deleted.');
      await load();
    } catch (err) {
      toast.error(extractApiError(err));
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-start justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold text-[#1F1A17]">Exclusive Deals &amp; Combos</h1>
          <p className="text-sm text-[#6E6259]">
            Pair one or more dishes with custom quantities into a bundle deal shown in the app’s <strong>Deals</strong> section.
          </p>
        </div>
        <Button onClick={openCreate}>
          <Plus className="h-4 w-4" /> Create Deal
        </Button>
      </div>

      {error && <ErrorBanner message={error} />}

      {showForm && (
        <form onSubmit={handleSubmit} className="rounded-2xl border border-[#E6DFD5] bg-white p-6 space-y-5">
          <div className="flex items-center justify-between">
            <h2 className="text-base font-bold text-[#1F1A17]">
              {editingId ? 'Edit Exclusive Deal' : 'New Exclusive Deal'}
            </h2>
            <button
              type="button"
              onClick={() => setShowForm(false)}
              className="rounded-lg p-1.5 text-[#6E6259] hover:bg-[#F6F5F3]"
            >
              <X className="h-4 w-4" />
            </button>
          </div>

          <div className="grid sm:grid-cols-2 gap-4">
            <div>
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Deal Title</label>
              <input
                required
                value={form.title}
                onChange={(e) => setForm((p) => ({ ...p, title: e.target.value }))}
                placeholder="e.g. Late Night Burger Combo"
                className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2 text-sm"
              />
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Bundle Deal Price (PKR)</label>
              <input
                required
                type="number"
                min="0"
                step="1"
                value={form.deal_price}
                onChange={(e) => setForm((p) => ({ ...p, deal_price: e.target.value }))}
                placeholder="1199"
                className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2 text-sm"
              />
            </div>

            <div className="sm:col-span-2">
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Description</label>
              <input
                value={form.description}
                onChange={(e) => setForm((p) => ({ ...p, description: e.target.value }))}
                placeholder="e.g. 2x Smash Burgers + Masala Fries + 2 Chilled Drinks"
                className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2 text-sm"
              />
            </div>

            <div className="sm:col-span-2 space-y-2">
              <label className="block text-xs font-semibold text-[#5A4F47]">Deal Image (optional — defaults to first dish photo)</label>
              <div className="flex flex-wrap items-center gap-2">
                <input
                  ref={fileRef}
                  type="file"
                  accept=".jpg,.jpeg,.png,.webp,image/jpeg,image/png,image/webp"
                  className="hidden"
                  onChange={(e) => {
                    const f = e.target.files?.[0];
                    e.target.value = '';
                    handleUpload(f);
                  }}
                />
                <Button type="button" variant="outline" size="sm" loading={uploading} onClick={() => fileRef.current?.click()}>
                  <UploadCloud className="h-4 w-4" /> Upload Image
                </Button>
                <input
                  type="url"
                  value={form.image_url}
                  onChange={(e) => setForm((p) => ({ ...p, image_url: e.target.value }))}
                  placeholder="https://... (optional)"
                  className="flex-1 min-w-[200px] rounded-xl border border-[#E6DFD5] px-3.5 py-2 text-xs"
                />
              </div>
            </div>
          </div>

          {/* Paired items + qty */}
          <div className="rounded-2xl border border-[#E6DFD5] bg-[#FAF8F5] p-4 space-y-3">
            <div className="flex items-center justify-between">
              <p className="text-sm font-bold text-[#1F1A17]">Paired Items &amp; Quantities</p>
              <Button type="button" variant="outline" size="sm" onClick={addRow}>
                <Plus className="h-3.5 w-3.5" /> Add Item
              </Button>
            </div>
            <div className="space-y-2">
              {form.items.map((row, idx) => (
                <div key={idx} className="flex flex-wrap items-center gap-2">
                  <select
                    required
                    value={row.menu_item_id}
                    onChange={(e) => updateRow(idx, { menu_item_id: e.target.value })}
                    className="flex-1 min-w-[200px] rounded-xl border border-[#E6DFD5] bg-white px-3 py-2 text-xs font-medium"
                  >
                    <option value="">Select dish...</option>
                    {menuItems.map((m) => (
                      <option key={m.id} value={m.id}>
                        {m.name} ({formatPKR(m.price)})
                      </option>
                    ))}
                  </select>
                  <div className="flex items-center gap-1 rounded-xl border border-[#E6DFD5] bg-white px-2.5 py-1.5">
                    <span className="text-[11px] font-semibold text-[#6E6259]">Qty</span>
                    <input
                      type="number"
                      min="1"
                      max="50"
                      value={row.quantity}
                      onChange={(e) => updateRow(idx, { quantity: e.target.value })}
                      className="w-12 text-xs font-bold text-center focus:outline-none"
                    />
                  </div>
                  <button
                    type="button"
                    onClick={() => removeRow(idx)}
                    className="rounded-lg p-1.5 text-[#6E6259] hover:bg-red-50 hover:text-red-600"
                    disabled={form.items.length <= 1}
                  >
                    <Trash2 className="h-4 w-4" />
                  </button>
                </div>
              ))}
            </div>
            <div className="flex flex-wrap items-center gap-3 pt-2 border-t border-[#E6DFD5] text-xs">
              <span className="text-[#6E6259]">
                Combined Value: <strong className="line-through">{formatPKR(computedOriginal)}</strong>
              </span>
              {parsedDealPrice > 0 && (
                <span className="inline-flex items-center gap-1 rounded-full bg-emerald-100 px-2.5 py-0.5 font-bold text-emerald-800">
                  <Percent className="h-3 w-3" /> Saves {formatPKR(savings)} ({savingsPct}% off)
                </span>
              )}
            </div>
          </div>

          <label className="inline-flex items-center gap-2 text-xs font-semibold text-[#1F1A17]">
            <input
              type="checkbox"
              checked={form.is_active}
              onChange={(e) => setForm((p) => ({ ...p, is_active: e.target.checked }))}
              className="h-4 w-4 accent-[#C84B28]"
            />
            Visible in customer app right away
          </label>

          <div className="flex justify-end gap-2 border-t border-[#EFEAE2] pt-4">
            <Button type="button" variant="ghost" onClick={() => setShowForm(false)}>Cancel</Button>
            <Button type="submit" loading={saving} disabled={uploading}>
              <Save className="h-4 w-4" /> {editingId ? 'Save Changes' : 'Create Deal'}
            </Button>
          </div>
        </form>
      )}

      {loading ? (
        <div className="h-52 rounded-2xl border border-[#E6DFD5] bg-white animate-pulse" />
      ) : deals.length === 0 ? (
        <div className="rounded-2xl border border-dashed border-[#D8CFC3] bg-white p-10 text-center space-y-2">
          <ImagePlus className="h-8 w-8 mx-auto text-[#C9BEB2]" />
          <p className="text-sm font-bold text-[#1F1A17]">No exclusive deals created yet</p>
          <p className="text-xs text-[#6E6259]">
            Click <strong>Create Deal</strong> to bundle dishes with special combo pricing for your app customers.
          </p>
        </div>
      ) : (
        <div className="grid gap-4 md:grid-cols-2 lg:grid-cols-3">
          {deals.map((deal) => (
            <div
              key={deal.id}
              className={`overflow-hidden rounded-2xl border bg-white ${
                deal.is_active ? 'border-[#E6DFD5]' : 'border-dashed border-[#D8CFC3] opacity-70'
              }`}
            >
              <div className="relative aspect-[16/10] bg-[#251E22]">
                {deal.image_url && (
                  <img src={deal.image_url} alt={deal.title} className="h-full w-full object-cover" />
                )}
                {deal.savings_percent > 0 && (
                  <span className="absolute top-2.5 left-2.5 rounded-full bg-[#E8B85D] px-2.5 py-0.5 text-[10px] font-extrabold text-[#252329]">
                    SAVE {Math.round(deal.savings_percent)}%
                  </span>
                )}
                <span
                  className={`absolute top-2.5 right-2.5 rounded-full px-2.5 py-0.5 text-[10px] font-bold ${
                    deal.is_active ? 'bg-emerald-600 text-white' : 'bg-neutral-800 text-neutral-200'
                  }`}
                >
                  {deal.is_active ? 'LIVE' : 'HIDDEN'}
                </span>
              </div>
              <div className="p-4 space-y-2">
                <h3 className="font-bold text-sm text-[#1F1A17]">{deal.title}</h3>
                {deal.description && <p className="text-xs text-[#6E6259] line-clamp-2">{deal.description}</p>}
                <div className="flex flex-wrap gap-1">
                  {(deal.items || []).map((it, i) => (
                    <span key={i} className="rounded-md bg-[#FAF3E8] px-2 py-0.5 text-[11px] font-semibold text-[#5A4F47]">
                      {it.quantity}× {it.name}
                    </span>
                  ))}
                </div>
                <div className="flex items-center justify-between pt-2 border-t border-[#EFEAE2]">
                  <div className="flex items-baseline gap-2">
                    <span className="text-xs line-through text-[#8B7F75]">{formatPKR(deal.original_price)}</span>
                    <span className="text-base font-extrabold text-[#C84B28]">{formatPKR(deal.deal_price)}</span>
                  </div>
                  <div className="flex items-center gap-1">
                    <button type="button" onClick={() => handleToggle(deal)} className="rounded-lg p-1.5 text-[#5A4F47] hover:bg-[#F6F5F3]" title="Toggle visibility">
                      {deal.is_active ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
                    </button>
                    <button type="button" onClick={() => openEdit(deal)} className="rounded-lg p-1.5 text-[#5A4F47] hover:bg-[#F6F5F3]" title="Edit">
                      <Pencil className="h-4 w-4" />
                    </button>
                    <button type="button" onClick={() => handleDelete(deal)} className="rounded-lg p-1.5 text-red-600 hover:bg-red-50" title="Delete">
                      <Trash2 className="h-4 w-4" />
                    </button>
                  </div>
                </div>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  );
}
