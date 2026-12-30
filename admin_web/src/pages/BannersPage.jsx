import { useEffect, useRef, useState } from 'react';
import {
  ArrowDown,
  ArrowUp,
  Eye,
  EyeOff,
  ImagePlus,
  Pencil,
  Plus,
  Save,
  Trash2,
  UploadCloud,
  X,
} from 'lucide-react';
import {
  createBanner,
  deleteBanner,
  fetchAllBanners,
  fetchMenuItems,
  updateBanner,
  uploadMenuImage,
} from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import { ErrorBanner } from '../components/common/StatusAndErrors.jsx';
import { useToast } from '../context/ToastContext.jsx';
import { extractApiError } from '../utils/formatters.js';

const EMPTY_FORM = {
  title: '',
  subtitle: '',
  badge_text: '',
  cta_label: 'Order Now',
  image_url: '',
  image_id: null,
  target_route: '/menu',
  target_menu_item_id: '',
  display_order: 0,
  hide_text_overlay: false,
  is_active: true,
};

const ROUTE_OPTIONS = [
  { value: '/menu', label: 'Full Menu' },
  { value: '/assistant', label: 'AI Host Chat' },
  { value: '/qr-scan', label: 'QR Table Scanner' },
  { value: '/orders', label: 'My Orders' },
  { value: '/categories', label: 'Categories' },
];

export default function BannersPage() {
  const toast = useToast();
  const fileRef = useRef(null);

  const [banners, setBanners] = useState([]);
  const [menuItems, setMenuItems] = useState([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [editingId, setEditingId] = useState(null);
  const [showForm, setShowForm] = useState(false);
  const [form, setForm] = useState(EMPTY_FORM);
  const [uploading, setUploading] = useState(false);
  const [saving, setSaving] = useState(false);

  const load = async () => {
    setLoading(true);
    setError('');
    try {
      const [list, menuList] = await Promise.all([fetchAllBanners(), fetchMenuItems()]);
      setBanners(Array.isArray(list) ? list : []);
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

  const openCreate = () => {
    setEditingId(null);
    setForm({ ...EMPTY_FORM, display_order: banners.length });
    setShowForm(true);
  };

  const openEdit = (banner) => {
    setEditingId(banner.id);
    setForm({
      title: banner.title || '',
      subtitle: banner.subtitle || '',
      badge_text: banner.badge_text || '',
      cta_label: banner.cta_label || '',
      image_url: banner.image_url || '',
      image_id: banner.image_id || null,
      target_route: banner.target_route || '/menu',
      target_menu_item_id: banner.target_menu_item_id || '',
      display_order: banner.display_order ?? 0,
      hide_text_overlay: Boolean(banner.hide_text_overlay),
      is_active: Boolean(banner.is_active),
    });
    setShowForm(true);
  };

  const handleUpload = async (file) => {
    if (!file) return;
    setUploading(true);
    setError('');
    try {
      const res = await uploadMenuImage(file);
      setForm((p) => ({ ...p, image_url: res.image_url, image_id: res.id }));
      toast.success('Poster uploaded to cloud storage.');
    } catch (err) {
      const msg = extractApiError(err);
      setError(msg);
      toast.error(msg);
    } finally {
      setUploading(false);
    }
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    if (!form.image_url.trim()) {
      toast.error('Please upload a poster image or paste a direct image URL.');
      return;
    }
    setSaving(true);
    setError('');
    try {
      const payload = {
        title: form.title.trim() || null,
        subtitle: form.subtitle.trim() || null,
        badge_text: form.badge_text.trim() || null,
        cta_label: form.cta_label.trim() || null,
        image_url: form.image_url.trim(),
        image_id: form.image_id || null,
        target_route: form.target_route || '/menu',
        target_menu_item_id: form.target_menu_item_id || null,
        display_order: Number(form.display_order) || 0,
        hide_text_overlay: Boolean(form.hide_text_overlay),
        is_active: Boolean(form.is_active),
      };
      if (editingId) {
        await updateBanner(editingId, payload);
        toast.success('Hero banner updated.');
      } else {
        await createBanner(payload);
        toast.success('New poster added to the Home Hero Banner!');
      }
      setShowForm(false);
      setEditingId(null);
      setForm(EMPTY_FORM);
      await load();
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setSaving(false);
    }
  };

  const handleToggleActive = async (banner) => {
    try {
      await updateBanner(banner.id, { is_active: !banner.is_active });
      toast.success(banner.is_active ? 'Poster hidden from app.' : 'Poster is now live on Home!');
      await load();
    } catch (err) {
      toast.error(extractApiError(err));
    }
  };

  const handleMove = async (index, delta) => {
    const target = index + delta;
    if (target < 0 || target >= banners.length) return;
    const a = banners[index];
    const b = banners[target];
    try {
      await Promise.all([
        updateBanner(a.id, { display_order: target }),
        updateBanner(b.id, { display_order: index }),
      ]);
      await load();
    } catch (err) {
      toast.error(extractApiError(err));
    }
  };

  const handleDelete = async (banner) => {
    if (!window.confirm(`Delete poster "${banner.title || 'Untitled poster'}"?`)) return;
    try {
      await deleteBanner(banner.id);
      toast.success('Poster deleted.');
      await load();
    } catch (err) {
      toast.error(extractApiError(err));
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-start justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold text-[#1F1A17]">Home Hero Banners</h1>
          <p className="text-sm text-[#6E6259]">
            Add, reorder, or hide promotional posters that appear permanently at the top of the customer Home screen. Recommended ratio: <strong>16:9 widescreen</strong>.
          </p>
        </div>
        <Button onClick={openCreate}>
          <Plus className="h-4 w-4" /> Add Poster
        </Button>
      </div>

      {error && <ErrorBanner message={error} />}

      {showForm && (
        <form
          onSubmit={handleSubmit}
          className="rounded-2xl border border-[#E6DFD5] bg-white p-6 space-y-5"
        >
          <div className="flex items-center justify-between">
            <h2 className="text-base font-bold text-[#1F1A17]">
              {editingId ? 'Edit Hero Poster' : 'Add New Hero Poster'}
            </h2>
            <button
              type="button"
              onClick={() => {
                setShowForm(false);
                setEditingId(null);
              }}
              className="rounded-lg p-1.5 text-[#6E6259] hover:bg-[#F6F5F3]"
            >
              <X className="h-4 w-4" />
            </button>
          </div>

          {/* Live 16:9 phone preview */}
          <div className="space-y-2">
            <p className="text-xs font-semibold text-[#5A4F47]">Live App Preview (16:9)</p>
            <div className="relative aspect-[16/9] max-w-xl overflow-hidden rounded-2xl border border-[#E6DFD5] bg-[#251E22]">
              {form.image_url ? (
                <img
                  src={form.image_url}
                  alt="Hero preview"
                  className="h-full w-full object-cover"
                />
              ) : (
                <div className="flex h-full w-full flex-col items-center justify-center text-[#B9AEB4] gap-2">
                  <ImagePlus className="h-8 w-8" />
                  <span className="text-xs">Upload a 16:9 poster image to preview</span>
                </div>
              )}
              {!form.hide_text_overlay && form.image_url && (
                <>
                  <div className="absolute inset-0 bg-gradient-to-r from-black/75 via-black/35 to-transparent" />
                  <div className="absolute inset-0 flex flex-col justify-center p-5 max-w-[70%]">
                    {form.badge_text && (
                      <span className="mb-1.5 inline-block w-fit rounded-full bg-[#E8B85D] px-2.5 py-0.5 text-[10px] font-bold uppercase tracking-wide text-[#252329]">
                        {form.badge_text}
                      </span>
                    )}
                    {form.title && (
                      <p className="text-lg font-extrabold leading-tight text-white">
                        {form.title}
                      </p>
                    )}
                    {form.subtitle && (
                      <p className="mt-1 text-xs text-[#EAE2DF] line-clamp-2">
                        {form.subtitle}
                      </p>
                    )}
                    {form.cta_label && (
                      <span className="mt-2.5 inline-block w-fit rounded-full bg-white px-3 py-1 text-[11px] font-bold text-[#681C32]">
                        {form.cta_label}
                      </span>
                    )}
                  </div>
                </>
              )}
            </div>
          </div>

          <div className="grid sm:grid-cols-2 gap-4">
            <div className="sm:col-span-2 space-y-2">
              <label className="block text-xs font-semibold text-[#5A4F47]">
                Poster Image (JPG / PNG / WebP up to 5 MB)
              </label>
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
                <Button
                  type="button"
                  variant="outline"
                  size="sm"
                  loading={uploading}
                  onClick={() => fileRef.current?.click()}
                >
                  <UploadCloud className="h-4 w-4" />
                  {form.image_url ? 'Replace Poster' : 'Upload Poster'}
                </Button>
                <input
                  required
                  type="url"
                  value={form.image_url}
                  onChange={(e) => setForm((p) => ({ ...p, image_url: e.target.value }))}
                  placeholder="https://... or auto-filled after upload"
                  className="flex-1 min-w-[220px] rounded-xl border border-[#E6DFD5] px-3.5 py-2 text-xs focus:border-[#C84B28] focus:outline-none"
                />
              </div>
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Headline (optional)</label>
              <input
                value={form.title}
                onChange={(e) => setForm((p) => ({ ...p, title: e.target.value }))}
                placeholder="e.g. Weekend Feast · 20% Off"
                className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2 text-sm"
              />
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Badge Text (optional)</label>
              <input
                value={form.badge_text}
                onChange={(e) => setForm((p) => ({ ...p, badge_text: e.target.value }))}
                placeholder="e.g. LIMITED OFFER"
                className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2 text-sm"
              />
            </div>

            <div className="sm:col-span-2">
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Subtitle (optional)</label>
              <input
                value={form.subtitle}
                onChange={(e) => setForm((p) => ({ ...p, subtitle: e.target.value }))}
                placeholder="e.g. Fresh charcoal BBQ, karahis & pizzas delivered hot"
                className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2 text-sm"
              />
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">CTA Button Label</label>
              <input
                value={form.cta_label}
                onChange={(e) => setForm((p) => ({ ...p, cta_label: e.target.value }))}
                placeholder="Order Now"
                className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2 text-sm"
              />
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">When customer taps poster</label>
              <select
                value={form.target_route}
                onChange={(e) => setForm((p) => ({ ...p, target_route: e.target.value }))}
                className="w-full rounded-xl border border-[#E6DFD5] bg-white px-3.5 py-2 text-sm"
              >
                {ROUTE_OPTIONS.map((opt) => (
                  <option key={opt.value} value={opt.value}>
                    {opt.label}
                  </option>
                ))}
              </select>
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Link to Specific Dish (optional — overrides tab)</label>
              <select
                value={form.target_menu_item_id}
                onChange={(e) => setForm((p) => ({ ...p, target_menu_item_id: e.target.value }))}
                className="w-full rounded-xl border border-[#E6DFD5] bg-white px-3.5 py-2 text-sm"
              >
                <option value="">None — open selected screen instead</option>
                {menuItems.map((item) => (
                  <option key={item.id} value={item.id}>
                    {item.name}
                  </option>
                ))}
              </select>
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Display Order</label>
              <input
                type="number"
                min="0"
                value={form.display_order}
                onChange={(e) => setForm((p) => ({ ...p, display_order: e.target.value }))}
                className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2 text-sm"
              />
            </div>

            <div className="flex flex-col justify-center gap-2 pt-2">
              <label className="inline-flex items-center gap-2 text-xs font-semibold text-[#1F1A17]">
                <input
                  type="checkbox"
                  checked={form.hide_text_overlay}
                  onChange={(e) => setForm((p) => ({ ...p, hide_text_overlay: e.target.checked }))}
                  className="h-4 w-4 accent-[#C84B28]"
                />
                Poster already has text (hide app overlay text)
              </label>
              <label className="inline-flex items-center gap-2 text-xs font-semibold text-[#1F1A17]">
                <input
                  type="checkbox"
                  checked={form.is_active}
                  onChange={(e) => setForm((p) => ({ ...p, is_active: e.target.checked }))}
                  className="h-4 w-4 accent-[#C84B28]"
                />
                Visible on customer Home screen
              </label>
            </div>
          </div>

          <div className="flex justify-end gap-2 border-t border-[#EFEAE2] pt-4">
            <Button
              type="button"
              variant="ghost"
              onClick={() => {
                setShowForm(false);
                setEditingId(null);
              }}
            >
              Cancel
            </Button>
            <Button type="submit" loading={saving} disabled={uploading}>
              <Save className="h-4 w-4" />
              {editingId ? 'Save Changes' : 'Publish Poster'}
            </Button>
          </div>
        </form>
      )}

      {loading ? (
        <div className="h-56 rounded-2xl border border-[#E6DFD5] bg-white animate-pulse" />
      ) : banners.length === 0 ? (
        <div className="rounded-2xl border border-dashed border-[#D8CFC3] bg-white p-10 text-center space-y-2">
          <p className="text-sm font-bold text-[#1F1A17]">No custom posters added yet</p>
          <p className="text-xs text-[#6E6259]">
            Right now the customer app shows your 3 built-in Orderyar Bistro posters. Upload your own posters here anytime to replace or expand the Home Hero Banner!
          </p>
        </div>
      ) : (
        <div className="grid gap-4 md:grid-cols-2">
          {banners.map((banner, idx) => (
            <div
              key={banner.id}
              className={`overflow-hidden rounded-2xl border bg-white ${
                banner.is_active ? 'border-[#E6DFD5]' : 'border-dashed border-[#D8CFC3] opacity-70'
              }`}
            >
              <div className="relative aspect-[16/9] bg-[#251E22]">
                <img
                  src={banner.image_url}
                  alt={banner.title || 'Poster'}
                  className="h-full w-full object-cover"
                />
                <span
                  className={`absolute top-2.5 left-2.5 rounded-full px-2.5 py-0.5 text-[10px] font-bold ${
                    banner.is_active
                      ? 'bg-emerald-600 text-white'
                      : 'bg-neutral-800 text-neutral-200'
                  }`}
                >
                  {banner.is_active ? `LIVE · #${idx + 1}` : 'HIDDEN'}
                </span>
                {banner.hide_text_overlay && (
                  <span className="absolute top-2.5 right-2.5 rounded-full bg-black/65 px-2.5 py-0.5 text-[10px] font-semibold text-white">
                    Pure Artwork
                  </span>
                )}
              </div>
              <div className="p-4 flex items-start justify-between gap-3">
                <div className="min-w-0">
                  <p className="font-bold text-sm text-[#1F1A17] truncate">
                    {banner.title || 'Untitled poster'}
                  </p>
                  {banner.subtitle && (
                    <p className="text-xs text-[#6E6259] line-clamp-1">{banner.subtitle}</p>
                  )}
                  <p className="mt-1 text-[11px] text-[#8B7F75]">
                    Tap opens:{' '}
                    <strong>
                      {banner.target_menu_item_id
                        ? `Dish: ${menuItems.find((m) => m.id === banner.target_menu_item_id)?.name || banner.target_menu_item_id}`
                        : (banner.target_route || '/menu')}
                    </strong>
                  </p>
                </div>
                <div className="flex items-center gap-1 shrink-0">
                  <button
                    type="button"
                    onClick={() => handleMove(idx, -1)}
                    disabled={idx === 0}
                    className="rounded-lg p-1.5 text-[#5A4F47] hover:bg-[#F6F5F3] disabled:opacity-30"
                    title="Move up"
                  >
                    <ArrowUp className="h-4 w-4" />
                  </button>
                  <button
                    type="button"
                    onClick={() => handleMove(idx, 1)}
                    disabled={idx === banners.length - 1}
                    className="rounded-lg p-1.5 text-[#5A4F47] hover:bg-[#F6F5F3] disabled:opacity-30"
                    title="Move down"
                  >
                    <ArrowDown className="h-4 w-4" />
                  </button>
                  <button
                    type="button"
                    onClick={() => handleToggleActive(banner)}
                    className="rounded-lg p-1.5 text-[#5A4F47] hover:bg-[#F6F5F3]"
                    title={banner.is_active ? 'Hide' : 'Show'}
                  >
                    {banner.is_active ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
                  </button>
                  <button
                    type="button"
                    onClick={() => openEdit(banner)}
                    className="rounded-lg p-1.5 text-[#5A4F47] hover:bg-[#F6F5F3]"
                    title="Edit"
                  >
                    <Pencil className="h-4 w-4" />
                  </button>
                  <button
                    type="button"
                    onClick={() => handleDelete(banner)}
                    className="rounded-lg p-1.5 text-red-600 hover:bg-red-50"
                    title="Delete"
                  >
                    <Trash2 className="h-4 w-4" />
                  </button>
                </div>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  );
}
