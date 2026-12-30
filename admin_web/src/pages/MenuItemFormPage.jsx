import { useEffect, useRef, useState } from 'react';
import { Link, useNavigate, useParams } from 'react-router-dom';
import { ArrowLeft, Box, CheckCircle2, ImagePlus, RefreshCw, Save, Trash2, UploadCloud } from 'lucide-react';
import {
  createMenuItem,
  fetchAllCategories,
  fetchMenuItemById,
  updateMenuItem,
  uploadMenuImage,
  uploadMenuModel,
} from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import { ErrorBanner } from '../components/common/StatusAndErrors.jsx';
import { useToast } from '../context/ToastContext.jsx';
import { extractApiError } from '../utils/formatters.js';

const INITIAL = {
  name: '',
  description: '',
  category_id: '',
  price: '',
  image_url: '',
  image_id: null,
  ar_enabled: false,
  model_3d_url: '',
  model_3d_id: null,
  tags: '',
  prep_time_minutes: '15',
  is_available: true,
  initial_stock: '15',
  low_stock_threshold: '5',
  unit: 'serving',
};

export default function MenuItemFormPage() {
  const { id } = useParams();
  const isEdit = Boolean(id);
  const navigate = useNavigate();
  const toast = useToast();
  const imgInputRef = useRef(null);
  const modelInputRef = useRef(null);

  const [categories, setCategories] = useState([]);
  const [form, setForm] = useState(INITIAL);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [uploadingImg, setUploadingImg] = useState(false);
  const [uploadingModel, setUploadingModel] = useState(false);
  const [dragActive, setDragActive] = useState(false);
  const [error, setError] = useState('');
  const [modelError, setModelError] = useState('');

  useEffect(() => {
    let active = true;
    setLoading(true);
    Promise.all([
      fetchAllCategories(),
      isEdit ? fetchMenuItemById(id) : Promise.resolve(null),
    ])
      .then(([cats, item]) => {
        if (!active) return;
        setCategories(cats);
        if (item) {
          setForm({
            name: item.name,
            description: item.description,
            category_id: item.category_id,
            price: String(item.price),
            image_url: item.image_url,
            image_id: item.image_id || null,
            ar_enabled: Boolean(item.ar_enabled),
            model_3d_url: item.model_3d_url || '',
            model_3d_id: item.model_3d_id || null,
            tags: (item.tags || []).join(', '),
            prep_time_minutes: String(item.prep_time_minutes ?? 15),
            is_available: Boolean(item.is_available),
            initial_stock: String(item.stock_quantity ?? 0),
            low_stock_threshold: String(item.low_stock_threshold ?? 5),
            unit: 'serving',
          });
        } else {
          setForm((prev) => ({ ...prev, category_id: cats[0]?.id || '' }));
        }
      })
      .catch((err) => {
        if (active) setError(extractApiError(err));
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, [id, isEdit]);

  const handleImageFile = async (file) => {
    if (!file) return;
    setUploadingImg(true);
    setError('');
    try {
      const res = await uploadMenuImage(file);
      setForm((p) => ({ ...p, image_url: res.image_url, image_id: res.id }));
      toast.success('Image uploaded successfully.');
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setUploadingImg(false);
    }
  };

  const validateModelFile = async (file) => {
    const MAX_BYTES = 15 * 1024 * 1024;
    const name = (file.name || '').toLowerCase();
    const isGlb = name.endsWith('.glb');
    const isGltf = name.endsWith('.gltf');

    if (!isGlb && !isGltf) {
      return 'Invalid file format. Please select a .glb or .gltf 3D model.';
    }
    if (file.size === 0) {
      return 'The selected 3D model file is empty.';
    }
    if (file.size > MAX_BYTES) {
      return '3D model exceeds the maximum allowed size of 15 MB.';
    }
    if (isGlb) {
      if (file.size < 12) {
        return 'Corrupted .glb file (file is too short to contain a valid glTF header).';
      }
      const header = new Uint8Array(await file.slice(0, 4).arrayBuffer());
      const isValidMagic =
        header[0] === 0x67 && // 'g'
        header[1] === 0x6c && // 'l'
        header[2] === 0x54 && // 'T'
        header[3] === 0x46;   // 'F'
      if (!isValidMagic) {
        return 'Corrupted or invalid .glb file (missing glTF binary signature).';
      }
    } else {
      try {
        const parsed = JSON.parse(await file.text());
        if (!parsed || typeof parsed !== 'object' || !parsed.asset) {
          return 'Corrupted .gltf file (missing required "asset" header).';
        }
      } catch {
        return 'Corrupted or invalid .gltf file (malformed JSON).';
      }
    }
    return null;
  };

  const handleModelFile = async (file) => {
    if (!file) return;
    setModelError('');
    setError('');
    const validationErr = await validateModelFile(file);
    if (validationErr) {
      setModelError(validationErr);
      toast.error(validationErr);
      return;
    }

    setUploadingModel(true);
    try {
      const res = await uploadMenuModel(file);
      setForm((p) => ({
        ...p,
        model_3d_url: res.image_url,
        model_3d_id: res.id,
        ar_enabled: true,
      }));
      toast.success('3D model uploaded and verified (.glb/.gltf). Click Save Changes to apply.');
    } catch (err) {
      const msg = extractApiError(err);
      setModelError(msg);
      setError(msg);
      toast.error(msg);
    } finally {
      setUploadingModel(false);
    }
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    setSaving(true);
    setError('');
    try {
      const base = {
        name: form.name.trim(),
        description: form.description.trim(),
        category_id: form.category_id,
        price: Number(form.price),
        image_url: form.image_url.trim(),
        image_id: form.image_id || undefined,
        ar_enabled: Boolean(form.ar_enabled && form.model_3d_url.trim()),
        model_3d_url: form.model_3d_url.trim() || null,
        model_3d_id: form.model_3d_id || null,
        tags: form.tags
          .split(',')
          .map((t) => t.trim())
          .filter(Boolean),
        prep_time_minutes: Number(form.prep_time_minutes),
        is_available: Boolean(form.is_available),
      };
      if (isEdit) {
        await updateMenuItem(id, base);
        toast.success(`Updated '${base.name}'.`);
      } else {
        await createMenuItem({
          ...base,
          initial_stock: Number(form.initial_stock),
          low_stock_threshold: Number(form.low_stock_threshold),
          unit: form.unit.trim() || 'serving',
        });
        toast.success(`Created '${base.name}'.`);
      }
      navigate('/menu');
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setSaving(false);
    }
  };

  return (
    <div className="max-w-3xl space-y-6">
      <div>
        <Link to="/menu" className="inline-flex items-center gap-1.5 text-sm font-medium text-[#6E6259] hover:text-[#C84B28]">
          <ArrowLeft className="h-4 w-4" /> Back to Menu Management
        </Link>
        <h1 className="mt-2 text-2xl font-bold text-[#1F1A17]">
          {isEdit ? 'Edit Menu Item' : 'Add New Menu Item'}
        </h1>
        <p className="text-sm text-[#6E6259]">
          Upload food photography, configure optional 3D/AR models, and save straight to MongoDB.
        </p>
      </div>

      {error && <ErrorBanner message={error} />}

      {loading ? (
        <div className="h-72 rounded-2xl border border-[#E6DFD5] bg-white animate-pulse" />
      ) : (
        <form onSubmit={handleSubmit} className="rounded-2xl border border-[#E6DFD5] bg-white p-6 space-y-6">
          <div className="grid sm:grid-cols-2 gap-4">
            <div className="sm:col-span-2">
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Dish Name</label>
              <input
                required
                value={form.name}
                onChange={(e) => setForm((p) => ({ ...p, name: e.target.value }))}
                placeholder="e.g. Peshawari Mutton Karahi"
                className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2.5 text-sm focus:border-[#C84B28] focus:outline-none"
              />
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Category</label>
              <select
                required
                value={form.category_id}
                onChange={(e) => setForm((p) => ({ ...p, category_id: e.target.value }))}
                className="w-full rounded-xl border border-[#E6DFD5] bg-white px-3.5 py-2.5 text-sm focus:border-[#C84B28] focus:outline-none"
              >
                {categories.map((cat) => (
                  <option key={cat.id} value={cat.id}>{cat.name}</option>
                ))}
              </select>
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Price (PKR)</label>
              <input
                required
                type="number"
                min="0"
                step="0.01"
                value={form.price}
                onChange={(e) => setForm((p) => ({ ...p, price: e.target.value }))}
                placeholder="650"
                className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2.5 text-sm focus:border-[#C84B28] focus:outline-none"
              />
            </div>

            <div className="sm:col-span-2">
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Description</label>
              <textarea
                required
                rows={3}
                value={form.description}
                onChange={(e) => setForm((p) => ({ ...p, description: e.target.value }))}
                placeholder="Describe ingredients, cooking style, and serving size..."
                className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2.5 text-sm focus:border-[#C84B28] focus:outline-none"
              />
            </div>

            {/* Drag-and-drop image upload + URL fallback */}
            <div className="sm:col-span-2 space-y-3">
              <label className="block text-xs font-semibold text-[#5A4F47]">
                Dish Image (Upload JPG/PNG/WebP up to 5 MB or paste URL)
              </label>
              <div
                onDragOver={(e) => {
                  e.preventDefault();
                  setDragActive(true);
                }}
                onDragLeave={() => setDragActive(false)}
                onDrop={(e) => {
                  e.preventDefault();
                  setDragActive(false);
                  const file = e.dataTransfer.files?.[0];
                  handleImageFile(file);
                }}
                className={`rounded-2xl border-2 border-dashed p-5 transition-colors flex flex-col sm:flex-row items-center gap-4 ${
                  dragActive ? 'border-[#C84B28] bg-[#FCECE7]/40' : 'border-[#E6DFD5] bg-[#FAF8F5]'
                }`}
              >
                {form.image_url ? (
                  <img
                    src={form.image_url}
                    alt="Preview"
                    className="h-24 w-32 rounded-xl object-cover border border-[#E6DFD5] shrink-0"
                    onError={(e) => { e.currentTarget.style.display = 'none'; }}
                  />
                ) : (
                  <div className="h-24 w-32 rounded-xl bg-white border border-[#E6DFD5] flex items-center justify-center shrink-0">
                    <ImagePlus className="h-7 w-7 text-[#C9BEB2]" />
                  </div>
                )}
                <div className="flex-1 text-center sm:text-left space-y-2">
                  <p className="text-xs text-[#5A4F47]">
                    Drag &amp; drop a dish photo here, or choose a file from your computer.
                  </p>
                  <div className="flex flex-wrap items-center justify-center sm:justify-start gap-2">
                    <input
                      ref={imgInputRef}
                      type="file"
                      accept=".jpg,.jpeg,.png,.webp,image/jpeg,image/png,image/webp"
                      className="hidden"
                      onChange={(e) => handleImageFile(e.target.files?.[0])}
                    />
                    <Button
                      type="button"
                      variant="outline"
                      size="sm"
                      loading={uploadingImg}
                      onClick={() => imgInputRef.current?.click()}
                    >
                      <UploadCloud className="h-4 w-4" />
                      {form.image_url ? 'Replace Image' : 'Upload Image'}
                    </Button>
                    {form.image_url && (
                      <Button
                        type="button"
                        variant="ghost"
                        size="sm"
                        onClick={() => setForm((p) => ({ ...p, image_url: '', image_id: null }))}
                      >
                        <Trash2 className="h-3.5 w-3.5 text-red-600" /> Remove
                      </Button>
                    )}
                  </div>
                </div>
              </div>
              <input
                required
                type="url"
                value={form.image_url}
                onChange={(e) => setForm((p) => ({ ...p, image_url: e.target.value }))}
                placeholder="https://... or auto-filled after upload"
                className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2 text-xs focus:border-[#C84B28] focus:outline-none"
              />
            </div>

            {/* Optional 3D / AR Dish Preview (restaurant discretion) */}
            <div className="sm:col-span-2 rounded-2xl border border-[#E6DFD5] bg-[#FAF8F5] p-5 space-y-3">
              <div className="flex items-start justify-between gap-3">
                <div className="flex items-center gap-2.5">
                  <span className="flex h-9 w-9 items-center justify-center rounded-xl bg-[#1B1714] text-[#F4A261]">
                    <Box className="h-4 w-4" />
                  </span>
                  <div>
                    <p className="text-sm font-bold text-[#1F1A17]">3D / AR Dish View (Optional)</p>
                    <p className="text-xs text-[#6E6259]">
                      Upload a `.glb` or `.gltf` model (max 15 MB) so customers can rotate this dish in 3D/AR.
                    </p>
                  </div>
                </div>
                <label className="inline-flex items-center gap-2 text-xs font-semibold text-[#1F1A17] shrink-0">
                  <input
                    type="checkbox"
                    checked={form.ar_enabled}
                    onChange={(e) => setForm((p) => ({ ...p, ar_enabled: e.target.checked }))}
                    className="h-4 w-4 accent-[#C84B28]"
                  />
                  Enable AR
                </label>
              </div>
              <div className="flex flex-wrap items-center gap-2">
                <input
                  ref={modelInputRef}
                  type="file"
                  accept=".glb,.gltf,model/gltf-binary,model/gltf+json"
                  className="hidden"
                  onChange={(e) => {
                    const f = e.target.files?.[0];
                    e.target.value = '';
                    handleModelFile(f);
                  }}
                />
                {form.model_3d_url.trim() ? (
                  <>
                    <span className="inline-flex items-center gap-1.5 rounded-lg bg-emerald-600 px-3 py-1.5 text-xs font-semibold text-white">
                      <CheckCircle2 className="h-4 w-4" /> Uploaded
                    </span>
                    <Button
                      type="button"
                      variant="outline"
                      size="sm"
                      loading={uploadingModel}
                      onClick={() => modelInputRef.current?.click()}
                    >
                      <RefreshCw className="h-3.5 w-3.5" /> Change Model
                    </Button>
                    <Button
                      type="button"
                      variant="ghost"
                      size="sm"
                      disabled={uploadingModel}
                      onClick={() => {
                        setModelError('');
                        setForm((p) => ({ ...p, model_3d_url: '', model_3d_id: null, ar_enabled: false }));
                      }}
                    >
                      <Trash2 className="h-3.5 w-3.5 text-red-600" /> Remove Model
                    </Button>
                  </>
                ) : (
                  <Button
                    type="button"
                    variant="outline"
                    size="sm"
                    loading={uploadingModel}
                    onClick={() => modelInputRef.current?.click()}
                  >
                    <UploadCloud className="h-4 w-4" /> Upload 3D Model (.glb/.gltf)
                  </Button>
                )}
              </div>
              {modelError && (
                <p className="text-xs font-medium text-red-600" role="alert">
                  {modelError}
                </p>
              )}
              <input
                type="url"
                value={form.model_3d_url}
                onChange={(e) => setForm((p) => ({ ...p, model_3d_url: e.target.value }))}
                placeholder="Optional direct .glb / .gltf URL (leave empty if not using AR)"
                className="w-full rounded-xl border border-[#E6DFD5] bg-white px-3.5 py-2 text-xs focus:border-[#C84B28] focus:outline-none"
              />
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Tags (comma separated)</label>
              <input
                value={form.tags}
                onChange={(e) => setForm((p) => ({ ...p, tags: e.target.value }))}
                placeholder="spicy, bbq, bestseller"
                className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2.5 text-sm"
              />
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Prep Time (minutes)</label>
              <input
                type="number"
                min="0"
                value={form.prep_time_minutes}
                onChange={(e) => setForm((p) => ({ ...p, prep_time_minutes: e.target.value }))}
                className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2.5 text-sm"
              />
            </div>

            {!isEdit && (
              <>
                <div>
                  <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Initial Stock Quantity</label>
                  <input
                    required
                    type="number"
                    min="0"
                    value={form.initial_stock}
                    onChange={(e) => setForm((p) => ({ ...p, initial_stock: e.target.value }))}
                    className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2.5 text-sm"
                  />
                </div>
                <div>
                  <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Low-Stock Warning Threshold</label>
                  <input
                    required
                    type="number"
                    min="0"
                    value={form.low_stock_threshold}
                    onChange={(e) => setForm((p) => ({ ...p, low_stock_threshold: e.target.value }))}
                    className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2.5 text-sm"
                  />
                </div>
                <div>
                  <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Unit</label>
                  <input
                    value={form.unit}
                    onChange={(e) => setForm((p) => ({ ...p, unit: e.target.value }))}
                    placeholder="serving / plate / piece"
                    className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2.5 text-sm"
                  />
                </div>
              </>
            )}
          </div>

          <label className="inline-flex items-center gap-2 text-sm font-medium text-[#1F1A17]">
            <input
              type="checkbox"
              checked={form.is_available}
              onChange={(e) => setForm((p) => ({ ...p, is_available: e.target.checked }))}
              className="h-4 w-4 accent-[#C84B28]"
            />
            Available for ordering immediately
          </label>

          <div className="flex items-center justify-end gap-3 border-t border-[#EFEAE2] pt-4">
            <Link to="/menu">
              <Button variant="ghost">Cancel</Button>
            </Link>
            <Button type="submit" loading={saving} disabled={uploadingImg || uploadingModel}>
              <Save className="h-4 w-4" />
              {isEdit ? 'Save Changes' : 'Create Menu Item'}
            </Button>
          </div>
        </form>
      )}
    </div>
  );
}
