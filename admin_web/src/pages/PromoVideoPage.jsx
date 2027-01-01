import { useEffect, useState } from 'react';
import { Film, Loader2, Save, Trash2, UploadCloud } from 'lucide-react';
import {
  deleteAdminPromoVideo,
  fetchAdminPromoVideo,
  fetchMenuItems,
  saveAdminPromoVideo,
  uploadPromoVideoFile,
} from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import { useToast } from '../context/ToastContext.jsx';
import { extractApiError } from '../utils/formatters.js';

export default function PromoVideoPage() {
  const toast = useToast();
  const [loading, setLoading] = useState(true);
  const [uploading, setUploading] = useState(false);
  const [saving, setSaving] = useState(false);
  const [menuItems, setMenuItems] = useState([]);
  const [form, setForm] = useState({
    title: '',
    caption: '',
    video_url: '',
    target_menu_item_id: '',
    is_active: true,
  });
  const [hasVideo, setHasVideo] = useState(false);

  useEffect(() => {
    let active = true;
    Promise.all([fetchAdminPromoVideo(), fetchMenuItems()])
      .then(([vid, items]) => {
        if (!active) return;
        setMenuItems(Array.isArray(items) ? items : []);
        if (vid) {
          setHasVideo(true);
          setForm({
            title: vid.title || '',
            caption: vid.caption || '',
            video_url: vid.video_url || '',
            target_menu_item_id: vid.target_menu_item_id || '',
            is_active: Boolean(vid.is_active),
          });
        }
      })
      .catch((err) => toast.error(extractApiError(err)))
      .finally(() => active && setLoading(false));
    return () => { active = false; };
  }, [toast]);

  const handleFile = async (e) => {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;
    setUploading(true);
    try {
      const res = await uploadPromoVideoFile(file);
      setForm((f) => ({ ...f, video_url: res.video_url }));
      toast.success('Video uploaded! Click Save Video to publish on the app homepage.');
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setUploading(false);
    }
  };

  const handleSave = async (e) => {
    e.preventDefault();
    if (!form.title.trim() || !form.video_url.trim()) {
      toast.error('Please enter a title and upload or paste a video URL.');
      return;
    }
    setSaving(true);
    try {
      await saveAdminPromoVideo({
        title: form.title.trim(),
        caption: form.caption.trim() || null,
        video_url: form.video_url.trim(),
        target_menu_item_id: form.target_menu_item_id || null,
        is_active: form.is_active,
      });
      setHasVideo(true);
      toast.success('Homepage promo video updated (only 1 active video displayed at a time).');
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setSaving(false);
    }
  };

  const handleRemove = async () => {
    if (!window.confirm('Remove the homepage promo video from the customer app?')) return;
    try {
      await deleteAdminPromoVideo();
      setHasVideo(false);
      setForm({ title: '', caption: '', video_url: '', target_menu_item_id: '', is_active: true });
      toast.success('Homepage video removed.');
    } catch (err) {
      toast.error(extractApiError(err));
    }
  };

  if (loading) {
    return (
      <div className="flex items-center justify-center py-20 text-[#6E6259]">
        <Loader2 className="h-6 w-6 animate-spin mr-2" /> Loading promo video settings...
      </div>
    );
  }

  return (
    <div className="space-y-6 max-w-4xl">
      <div>
        <h1 className="text-2xl font-bold flex items-center gap-2">
          <Film className="h-6 w-6 text-[#C84B28]" /> Homepage Promo Video
        </h1>
        <p className="text-sm text-[#6E6259] mt-1">
          Display <strong>one featured video</strong> on the customer app homepage right below the hero details. Uploading or saving replaces the previous video.
        </p>
      </div>

      <form onSubmit={handleSave} className="rounded-2xl border border-[#E6DFD5] bg-white p-6 space-y-5 shadow-sm">
        <div className="grid gap-4 md:grid-cols-2">
          <div>
            <label className="text-xs font-semibold uppercase tracking-wide text-[#6E6259]">Video Title *</label>
            <input
              type="text"
              value={form.title}
              onChange={(e) => setForm((f) => ({ ...f, title: e.target.value }))}
              placeholder="e.g., Sizzling Chicken Karahi Night"
              className="mt-1.5 w-full rounded-xl border border-[#DCD4C8] px-3.5 py-2.5 text-sm focus:border-[#C84B28] focus:outline-none"
              required
            />
          </div>
          <div>
            <label className="text-xs font-semibold uppercase tracking-wide text-[#6E6259]">Link to Menu Item (Optional)</label>
            <select
              value={form.target_menu_item_id}
              onChange={(e) => setForm((f) => ({ ...f, target_menu_item_id: e.target.value }))}
              className="mt-1.5 w-full rounded-xl border border-[#DCD4C8] px-3.5 py-2.5 text-sm focus:border-[#C84B28] focus:outline-none"
            >
              <option value="">No direct dish link</option>
              {menuItems.map((it) => (
                <option key={it.id} value={it.id}>{it.name} (Rs. {it.price})</option>
              ))}
            </select>
          </div>
        </div>

        <div>
          <label className="text-xs font-semibold uppercase tracking-wide text-[#6E6259]">Short Caption (Optional)</label>
          <input
            type="text"
            value={form.caption}
            onChange={(e) => setForm((f) => ({ ...f, caption: e.target.value }))}
            placeholder="e.g., Prepared fresh over live charcoal flame"
            className="mt-1.5 w-full rounded-xl border border-[#DCD4C8] px-3.5 py-2.5 text-sm focus:border-[#C84B28] focus:outline-none"
          />
        </div>

        <div className="rounded-xl border border-dashed border-[#D5CCBF] bg-[#FAF8F5] p-4 space-y-3">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div>
              <p className="text-sm font-semibold">Upload MP4 / WebM / MOV (max 10 MB)</p>
              <p className="text-xs text-[#6E6259]">Stored on Cloudinary CDN for smooth mobile streaming, or paste a direct HTTPS MP4 URL below.</p>
            </div>
            <label className="cursor-pointer inline-flex items-center gap-2 rounded-xl bg-[#1F1A17] px-4 py-2 text-xs font-semibold text-white hover:bg-[#3A312C]">
              {uploading ? <Loader2 className="h-4 w-4 animate-spin" /> : <UploadCloud className="h-4 w-4" />}
              {uploading ? 'Uploading...' : 'Upload Video'}
              <input type="file" accept="video/mp4,video/webm,video/quicktime" className="hidden" onChange={handleFile} disabled={uploading} />
            </label>
          </div>
          <input
            type="url"
            value={form.video_url}
            onChange={(e) => setForm((f) => ({ ...f, video_url: e.target.value }))}
            placeholder="https://res.cloudinary.com/.../promo.mp4"
            className="w-full rounded-xl border border-[#DCD4C8] bg-white px-3.5 py-2 text-sm focus:border-[#C84B28] focus:outline-none"
          />
        </div>

        {form.video_url && (
          <div className="space-y-2">
            <p className="text-xs font-semibold uppercase tracking-wide text-[#6E6259]">Live Preview</p>
            <div className="overflow-hidden rounded-2xl border border-[#E6DFD5] bg-black max-h-72">
              <video src={form.video_url} controls muted playsInline className="w-full max-h-72 object-contain" />
            </div>
          </div>
        )}

        <label className="flex items-center gap-2.5 text-sm font-medium cursor-pointer">
          <input
            type="checkbox"
            checked={form.is_active}
            onChange={(e) => setForm((f) => ({ ...f, is_active: e.target.checked }))}
            className="h-4 w-4 accent-[#C84B28]"
          />
          Show this video on the Customer App homepage
        </label>

        <div className="flex flex-wrap items-center justify-between gap-3 pt-2 border-t border-[#EFECE6]">
          {hasVideo ? (
            <Button type="button" variant="outline" onClick={handleRemove} className="text-red-600 border-red-200 hover:bg-red-50">
              <Trash2 className="h-4 w-4" /> Remove Video
            </Button>
          ) : <span />}
          <Button type="submit" loading={saving}>
            <Save className="h-4 w-4" /> Save Video
          </Button>
        </div>
      </form>
    </div>
  );
}
