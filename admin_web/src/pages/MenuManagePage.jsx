import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import { ImagePlus, Pencil, Plus, Search, Trash2, UploadCloud } from 'lucide-react';
import {
  applyBulkSale,
  createCategory,
  createMenuItem,
  deleteCategory,
  deleteMenuItem,
  fetchAllCategories,
  fetchMenuItems,
  toggleMenuAvailability,
  updateCategory,
  updateMenuItem,
  uploadMenuImage,
} from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import Dialog from '../components/common/Dialog.jsx';
import { TableSkeletonRows } from '../components/common/Skeleton.jsx';
import { ErrorBanner } from '../components/common/StatusAndErrors.jsx';
import { useToast } from '../context/ToastContext.jsx';
import { extractApiError, formatPKR } from '../utils/formatters.js';

const EMPTY_ITEM = { name: '', description: '', category_id: '', price: '', image_url: '', tags: '', prep_time_minutes: 15, is_available: true, initial_stock: 10, low_stock_threshold: 5, unit: 'serving' };
const EMPTY_CAT = { name: '', description: '', image_url: '', display_order: 1, is_active: true };

export default function MenuManagePage() {
  const toast = useToast();
  const [tab, setTab] = useState('items');
  const [items, setItems] = useState([]);
  const [categories, setCategories] = useState([]);
  const [search, setSearch] = useState('');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  const [itemModal, setItemModal] = useState(false);
  const [editingItem, setEditingItem] = useState(null);
  const [itemForm, setItemForm] = useState(EMPTY_ITEM);
  const [savingItem, setSavingItem] = useState(false);

  const [catModal, setCatModal] = useState(false);
  const [editingCat, setEditingCat] = useState(null);
  const [catForm, setCatForm] = useState(EMPTY_CAT);
  const [savingCat, setSavingCat] = useState(false);
  const [uploadingCatImg, setUploadingCatImg] = useState(false);
  const catImgInputRef = useRef(null);

  const [deleteTarget, setDeleteTarget] = useState(null);
  const [deleting, setDeleting] = useState(false);
  const [selectedIds, setSelectedIds] = useState([]);
  const [bulkBusy, setBulkBusy] = useState(false);
  const [bulkSalePct, setBulkSalePct] = useState('20');

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const [m, c] = await Promise.all([fetchMenuItems(), fetchAllCategories()]);
      setItems(m);
      setCategories(c);
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  const filtered = useMemo(() => {
    if (!search.trim()) return items;
    const q = search.trim().toLowerCase();
    return items.filter((i) => i.name.toLowerCase().includes(q) || (i.category_name || '').toLowerCase().includes(q));
  }, [items, search]);

  const handleSaveItem = async (e) => {
    e.preventDefault();
    setSavingItem(true);
    try {
      const base = {
        name: itemForm.name.trim(),
        description: itemForm.description.trim(),
        category_id: itemForm.category_id,
        price: Number(itemForm.price),
        image_url: itemForm.image_url.trim(),
        tags: itemForm.tags.split(',').map((t) => t.trim()).filter(Boolean),
        prep_time_minutes: Number(itemForm.prep_time_minutes),
        is_available: Boolean(itemForm.is_available),
      };
      if (editingItem) {
        await updateMenuItem(editingItem.id, base);
        toast.success(`Updated '${base.name}'.`);
      } else {
        await createMenuItem({ ...base, initial_stock: Number(itemForm.initial_stock), low_stock_threshold: Number(itemForm.low_stock_threshold), unit: itemForm.unit || 'serving' });
        toast.success(`Added '${base.name}'.`);
      }
      setItemModal(false);
      await load();
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setSavingItem(false);
    }
  };

  const handleCatImageFile = async (file) => {
    if (!file) return;
    setUploadingCatImg(true);
    try {
      const res = await uploadMenuImage(file);
      setCatForm((p) => ({ ...p, image_url: res.image_url }));
      toast.success('Category image uploaded.');
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setUploadingCatImg(false);
    }
  };

  const handleSaveCat = async (e) => {
    e.preventDefault();
    setSavingCat(true);
    try {
      const payload = {
        name: catForm.name.trim(),
        description: catForm.description.trim() || null,
        image_url: catForm.image_url.trim() || null,
        display_order: Number(catForm.display_order),
        is_active: Boolean(catForm.is_active),
      };
      if (editingCat) await updateCategory(editingCat.id, payload);
      else await createCategory(payload);
      toast.success('Category saved.');
      setCatModal(false);
      await load();
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setSavingCat(false);
    }
  };

  const handleDelete = async () => {
    if (!deleteTarget) return;
    setDeleting(true);
    try {
      if (deleteTarget.type === 'item') await deleteMenuItem(deleteTarget.id);
      else await deleteCategory(deleteTarget.id);
      toast.success(`Deleted '${deleteTarget.name}'.`);
      setDeleteTarget(null);
      await load();
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setDeleting(false);
    }
  };

  const toggleSelect = (id) => {
    setSelectedIds((prev) => (prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id]));
  };

  const toggleSelectAll = () => {
    const visibleIds = filtered.map((i) => i.id);
    const allSelected = visibleIds.length > 0 && visibleIds.every((id) => selectedIds.includes(id));
    setSelectedIds(allSelected ? [] : visibleIds);
  };

  const runBulkAvailability = async (makeAvailable) => {
    if (selectedIds.length === 0) return;
    setBulkBusy(true);
    try {
      await Promise.all(selectedIds.map((id) => toggleMenuAvailability(id, makeAvailable)));
      toast.success(`Marked ${selectedIds.length} item(s) as ${makeAvailable ? 'Available' : 'Unavailable'}.`);
      setSelectedIds([]);
      await load();
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setBulkBusy(false);
    }
  };

  const runBulkSale = async (pct) => {
    if (selectedIds.length === 0) return;
    const value = Math.max(0, Math.min(90, Number(pct) || 0));
    setBulkBusy(true);
    try {
      await applyBulkSale({ menu_item_ids: selectedIds, sale_percent: value });
      toast.success(
        value > 0
          ? `Applied ${value}% sale to ${selectedIds.length} item(s)!`
          : `Cleared sale from ${selectedIds.length} item(s).`,
      );
      setSelectedIds([]);
      await load();
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setBulkBusy(false);
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold">Menu Management</h1>
          <p className="text-sm text-[#6E6259]">Manage dishes, categories, prices, and availability.</p>
        </div>
        {tab === 'items' ? (
          <Link to="/menu/new">
            <Button size="sm">
              <Plus className="h-4 w-4" /> Add Food Item
            </Button>
          </Link>
        ) : (
          <Button size="sm" onClick={() => { setEditingCat(null); setCatForm({ ...EMPTY_CAT, display_order: categories.length + 1 }); setCatModal(true); }}>
            <Plus className="h-4 w-4" /> Add Category
          </Button>
        )}
      </div>

      <div className="flex gap-2 border-b border-[#E6DFD5]">
        {[['items', `Menu Items (${items.length})`], ['categories', `Categories (${categories.length})`]].map(([k, label]) => (
          <button key={k} type="button" onClick={() => setTab(k)} className={`px-4 py-2 text-sm font-semibold border-b-2 -mb-px ${tab === k ? 'border-[#C84B28] text-[#C84B28]' : 'border-transparent text-[#6E6259]'}`}>
            {label}
          </button>
        ))}
      </div>

      {error && <ErrorBanner message={error} onRetry={load} />}

      {tab === 'items' ? (
        <div className="space-y-4">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div className="relative max-w-sm flex-1 min-w-[220px]">
              <Search className="absolute left-3 top-1/2 -translate-y-1/2 h-4 w-4 text-[#6E6259]" />
              <input value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Search dish..." className="w-full rounded-xl border border-[#E6DFD5] bg-white py-2 pl-9 pr-3 text-sm" />
            </div>
            {selectedIds.length > 0 && (
              <div className="flex flex-wrap items-center gap-2 rounded-xl border border-[#E6DFD5] bg-[#FAF8F5] px-3 py-1.5 text-xs">
                <span className="font-semibold text-[#1F1A17]">{selectedIds.length} selected</span>
                <Button size="sm" variant="outline" loading={bulkBusy} onClick={() => runBulkAvailability(true)}>Mark Available</Button>
                <Button size="sm" variant="outline" loading={bulkBusy} onClick={() => runBulkAvailability(false)}>Mark Unavailable</Button>
                <div className="flex items-center gap-1 rounded-lg border border-[#E6DFD5] bg-white px-2 py-1">
                  <input
                    type="number"
                    min="0"
                    max="90"
                    step="1"
                    value={bulkSalePct}
                    onChange={(e) => setBulkSalePct(e.target.value)}
                    className="w-12 text-xs font-bold text-center focus:outline-none"
                    aria-label="Bulk sale percentage"
                  />
                  <span className="text-[11px] font-semibold text-[#6E6259]">%</span>
                </div>
                <Button size="sm" loading={bulkBusy} onClick={() => runBulkSale(bulkSalePct)}>Set Sale</Button>
                <Button size="sm" variant="ghost" loading={bulkBusy} onClick={() => runBulkSale(0)}>Clear Sale</Button>
                <button type="button" onClick={() => setSelectedIds([])} className="text-[#6E6259] hover:text-[#1F1A17] px-1">Cancel</button>
              </div>
            )}
          </div>
          <div className="rounded-2xl border border-[#E6DFD5] bg-white overflow-x-auto">
            <table className="w-full text-sm">
              <thead className="bg-[#FAF8F5] text-left text-xs font-semibold text-[#6E6259]">
                <tr>
                  <th className="pl-5 pr-2 py-3 w-8">
                    <input
                      type="checkbox"
                      aria-label="Select all visible dishes"
                      checked={filtered.length > 0 && filtered.every((i) => selectedIds.includes(i.id))}
                      onChange={toggleSelectAll}
                      className="h-4 w-4 accent-[#C84B28]"
                    />
                  </th>
                  <th className="px-5 py-3">Item</th><th className="px-5 py-3">Category</th><th className="px-5 py-3">Price</th><th className="px-5 py-3">Stock</th><th className="px-5 py-3">Availability</th><th className="px-5 py-3 text-right">Actions</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#EFEAE2]">
                {loading ? <TableSkeletonRows rows={6} cols={7} /> : filtered.map((item) => (
                  <tr key={item.id}>
                    <td className="pl-5 pr-2 py-3">
                      <input
                        type="checkbox"
                        aria-label={`Select ${item.name}`}
                        checked={selectedIds.includes(item.id)}
                        onChange={() => toggleSelect(item.id)}
                        className="h-4 w-4 accent-[#C84B28]"
                      />
                    </td>
                    <td className="px-5 py-3 font-semibold">{item.name}</td>
                    <td className="px-5 py-3 text-[#5A4F47]">{item.category_name}</td>
                    <td className="px-5 py-3">
                      {Number(item.sale_percent) > 0 ? (
                        <div className="flex flex-wrap items-center gap-1.5">
                          <span className="text-xs line-through text-[#8B7F75]">{formatPKR(item.price)}</span>
                          <span className="font-bold text-[#C84B28]">{formatPKR(item.effective_price ?? item.price * (1 - item.sale_percent / 100))}</span>
                          <span className="rounded-full bg-[#FDECEC] px-2 py-0.5 text-[10px] font-extrabold text-[#A8324A]">
                            -{Number(item.sale_percent)}%
                          </span>
                        </div>
                      ) : (
                        <span className="font-semibold">{formatPKR(item.price)}</span>
                      )}
                    </td>
                    <td className="px-5 py-3">{item.stock_quantity ?? 0}</td>
                    <td className="px-5 py-3">
                      <button type="button" onClick={async () => {
                        try {
                          const upd = await toggleMenuAvailability(item.id, !item.is_available);
                          setItems((prev) => prev.map((x) => (x.id === item.id ? upd : x)));
                        } catch (err) { toast.error(extractApiError(err)); }
                      }} className={`rounded-full px-3 py-0.5 text-xs font-semibold ${item.is_available ? 'bg-[#E9F5EE] text-[#235D3F]' : 'bg-slate-100 text-slate-600'}`}>
                        {item.is_available ? 'Available' : 'Unavailable'}
                      </button>
                    </td>
                    <td className="px-5 py-3 text-right">
                      <Link to={`/menu/${item.id}/edit`} className="inline-flex p-2 text-[#5A4F47] hover:text-[#1F1A17]" aria-label={`Edit ${item.name}`}><Pencil className="h-4 w-4" /></Link>
                      <button type="button" onClick={() => setDeleteTarget({ type: 'item', id: item.id, name: item.name })} className="p-2 text-[#5A4F47] hover:text-red-600" aria-label={`Delete ${item.name}`}><Trash2 className="h-4 w-4" /></button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      ) : (
        <div className="rounded-2xl border border-[#E6DFD5] bg-white overflow-x-auto">
          <table className="w-full text-sm">
            <thead className="bg-[#FAF8F5] text-left text-xs font-semibold text-[#6E6259]">
              <tr><th className="px-5 py-3">Order</th><th className="px-5 py-3">Image</th><th className="px-5 py-3">Name</th><th className="px-5 py-3">Description</th><th className="px-5 py-3 text-right">Actions</th></tr>
            </thead>
            <tbody className="divide-y divide-[#EFEAE2]">
              {categories.map((cat) => (
                <tr key={cat.id}>
                  <td className="px-5 py-3">{cat.display_order}</td>
                  <td className="px-5 py-3">
                    {cat.image_url ? (
                      <img src={cat.image_url} alt={cat.name} className="h-11 w-11 rounded-xl object-cover border border-[#E6DFD5]" />
                    ) : (
                      <div className="h-11 w-11 rounded-xl bg-[#FAF3E8] border border-[#E6DFD5] flex items-center justify-center text-[#B8ABA0]">
                        <ImagePlus className="h-4 w-4" />
                      </div>
                    )}
                  </td>
                  <td className="px-5 py-3 font-semibold">{cat.name}</td>
                  <td className="px-5 py-3 text-[#5A4F47]">{cat.description || '—'}</td>
                  <td className="px-5 py-3 text-right">
                    <button type="button" onClick={() => { setEditingCat(cat); setCatForm({ name: cat.name, description: cat.description || '', image_url: cat.image_url || '', display_order: cat.display_order, is_active: cat.is_active }); setCatModal(true); }} className="p-2 text-[#5A4F47] hover:text-[#1F1A17]"><Pencil className="h-4 w-4" /></button>
                    <button type="button" onClick={() => setDeleteTarget({ type: 'category', id: cat.id, name: cat.name })} className="p-2 text-[#5A4F47] hover:text-red-600"><Trash2 className="h-4 w-4" /></button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}

      <Dialog open={itemModal} onClose={() => !savingItem && setItemModal(false)} title={editingItem ? 'Edit Menu Item' : 'Add Menu Item'}>
        <form onSubmit={handleSaveItem} className="space-y-3 text-sm">
          <input required placeholder="Dish name" value={itemForm.name} onChange={(e) => setItemForm((p) => ({ ...p, name: e.target.value }))} className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2" />
          <div className="grid grid-cols-2 gap-3">
            <select required value={itemForm.category_id} onChange={(e) => setItemForm((p) => ({ ...p, category_id: e.target.value }))} className="rounded-xl border border-[#E6DFD5] px-3 py-2 bg-white">
              {categories.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
            </select>
            <input required type="number" min="0" step="0.01" placeholder="Price (PKR)" value={itemForm.price} onChange={(e) => setItemForm((p) => ({ ...p, price: e.target.value }))} className="rounded-xl border border-[#E6DFD5] px-3 py-2" />
          </div>
          <textarea required rows={2} placeholder="Description" value={itemForm.description} onChange={(e) => setItemForm((p) => ({ ...p, description: e.target.value }))} className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2" />
          <input required type="url" placeholder="Image URL" value={itemForm.image_url} onChange={(e) => setItemForm((p) => ({ ...p, image_url: e.target.value }))} className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2" />
          {!editingItem && (
            <div className="grid grid-cols-2 gap-3">
              <input required type="number" min="0" placeholder="Initial stock" value={itemForm.initial_stock} onChange={(e) => setItemForm((p) => ({ ...p, initial_stock: e.target.value }))} className="rounded-xl border border-[#E6DFD5] px-3 py-2" />
              <input required type="number" min="0" placeholder="Low-stock alert" value={itemForm.low_stock_threshold} onChange={(e) => setItemForm((p) => ({ ...p, low_stock_threshold: e.target.value }))} className="rounded-xl border border-[#E6DFD5] px-3 py-2" />
            </div>
          )}
          <div className="flex justify-end gap-2 pt-2">
            <Button variant="ghost" onClick={() => setItemModal(false)}>Cancel</Button>
            <Button type="submit" loading={savingItem}>Save</Button>
          </div>
        </form>
      </Dialog>

      <Dialog open={catModal} onClose={() => !savingCat && setCatModal(false)} title={editingCat ? 'Edit Category' : 'Add Category'}>
        <form onSubmit={handleSaveCat} className="space-y-3 text-sm">
          <input required placeholder="Category name" value={catForm.name} onChange={(e) => setCatForm((p) => ({ ...p, name: e.target.value }))} className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2" />
          <textarea rows={2} placeholder="Description" value={catForm.description} onChange={(e) => setCatForm((p) => ({ ...p, description: e.target.value }))} className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2" />
          <div className="space-y-2 rounded-xl border border-[#E6DFD5] bg-[#FAF8F5] p-3">
            <p className="text-xs font-semibold text-[#5A4F47]">Category Picture (optional)</p>
            <div className="flex items-center gap-3">
              {catForm.image_url ? (
                <img src={catForm.image_url} alt="Preview" className="h-14 w-14 rounded-xl object-cover border border-[#E6DFD5]" />
              ) : (
                <div className="h-14 w-14 rounded-xl bg-white border border-[#E6DFD5] flex items-center justify-center text-[#B8ABA0]">
                  <ImagePlus className="h-5 w-5" />
                </div>
              )}
              <div className="flex-1 space-y-1.5">
                <input
                  ref={catImgInputRef}
                  type="file"
                  accept=".jpg,.jpeg,.png,.webp,image/jpeg,image/png,image/webp"
                  className="hidden"
                  onChange={(e) => {
                    const f = e.target.files?.[0];
                    e.target.value = '';
                    handleCatImageFile(f);
                  }}
                />
                <Button type="button" variant="outline" size="sm" loading={uploadingCatImg} onClick={() => catImgInputRef.current?.click()}>
                  <UploadCloud className="h-3.5 w-3.5" /> {catForm.image_url ? 'Change Picture' : 'Upload Picture'}
                </Button>
                <input
                  type="url"
                  placeholder="https://... (optional)"
                  value={catForm.image_url}
                  onChange={(e) => setCatForm((p) => ({ ...p, image_url: e.target.value }))}
                  className="w-full rounded-lg border border-[#E6DFD5] bg-white px-2.5 py-1.5 text-xs"
                />
              </div>
            </div>
          </div>
          <input type="number" min="0" value={catForm.display_order} onChange={(e) => setCatForm((p) => ({ ...p, display_order: e.target.value }))} className="w-32 rounded-xl border border-[#E6DFD5] px-3 py-2" />
          <div className="flex justify-end gap-2 pt-2">
            <Button variant="ghost" onClick={() => setCatModal(false)}>Cancel</Button>
            <Button type="submit" loading={savingCat} disabled={uploadingCatImg}>Save</Button>
          </div>
        </form>
      </Dialog>

      <Dialog open={Boolean(deleteTarget)} onClose={() => setDeleteTarget(null)} title={`Delete ${deleteTarget?.name}?`} footer={<><Button variant="ghost" onClick={() => setDeleteTarget(null)}>Cancel</Button><Button variant="danger" loading={deleting} onClick={handleDelete}>Delete</Button></>}>
        <p className="text-sm text-[#5A4F47]">This action cannot be undone.</p>
      </Dialog>
    </div>
  );
}
