import { useCallback, useEffect, useState } from 'react';
import { Ban, Download, Plus, Printer, QrCode, RefreshCw } from 'lucide-react';
import { deactivateQRCode, fetchAdminQRCodes, generateQRCode } from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import { ErrorBanner } from '../components/common/StatusAndErrors.jsx';
import { useToast } from '../context/ToastContext.jsx';
import { extractApiError } from '../utils/formatters.js';

const API_ORIGIN = (import.meta.env.VITE_API_BASE_URL || 'http://127.0.0.1:8000/api/v1').replace(/\/api\/v1\/?$/, '');

export default function QRManagementPage() {
  const toast = useToast();
  const [codes, setCodes] = useState([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [qrType, setQrType] = useState('table');
  const [tableNumber, setTableNumber] = useState('');
  const [label, setLabel] = useState('');
  const [generating, setGenerating] = useState(false);

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      setCodes(await fetchAdminQRCodes());
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  const handleGenerate = async (e) => {
    e.preventDefault();
    setGenerating(true);
    try {
      await generateQRCode({
        qr_type: qrType,
        table_number: qrType === 'table' ? tableNumber.trim() : undefined,
        label: label.trim() || undefined,
      });
      toast.success('Secure QR code generated.');
      setTableNumber('');
      setLabel('');
      load();
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setGenerating(false);
    }
  };

  const handleDeactivate = async (qr) => {
    try {
      await deactivateQRCode(qr.id);
      toast.info(`QR code '${qr.label}' deactivated.`);
      load();
    } catch (err) {
      toast.error(extractApiError(err));
    }
  };

  const handlePrint = (qr) => {
    const imgSrc = `${API_ORIGIN}${qr.image_url}`;
    const win = window.open('', '_blank', 'width=420,height=520');
    if (!win) return;
    win.document.write(
      `<html><head><title>${qr.label} — Orderyar QR</title></head><body style="font-family:sans-serif;text-align:center;padding:32px;"><h2>Orderyar Bistro</h2><p style="font-size:18px;font-weight:bold;">${qr.label}</p><img src="${imgSrc}" style="width:260px;height:260px;"/><p style="color:#666;margin-top:16px;">Scan with the Orderyar app to browse &amp; order</p><script>window.onload=()=>window.print();</script></body></html>`
    );
    win.document.close();
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-bold text-[#1F1A17]">QR Code Management</h1>
          <p className="text-sm text-[#6E6259]">
            Generate opaque, secure restaurant and table QR codes—no database IDs or auth tokens are exposed.
          </p>
        </div>
        <Button variant="outline" size="sm" onClick={load}>
          <RefreshCw className="h-3.5 w-3.5" /> Refresh
        </Button>
      </div>

      <form onSubmit={handleGenerate} className="rounded-2xl border border-[#E6DFD5] bg-white p-5 flex flex-wrap items-end gap-3">
        <div>
          <label className="block text-xs font-semibold text-[#5A4F47] mb-1">QR Type</label>
          <select
            value={qrType}
            onChange={(e) => setQrType(e.target.value)}
            className="rounded-xl border border-[#E6DFD5] bg-white px-3.5 py-2 text-sm"
          >
            <option value="table">Table QR (Dine-in)</option>
            <option value="restaurant">Main Restaurant QR</option>
          </select>
        </div>
        {qrType === 'table' && (
          <div>
            <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Table Number</label>
            <input
              required
              value={tableNumber}
              onChange={(e) => setTableNumber(e.target.value)}
              placeholder="e.g. 5"
              className="w-28 rounded-xl border border-[#E6DFD5] px-3.5 py-2 text-sm"
            />
          </div>
        )}
        <div className="flex-1 min-w-[200px]">
          <label className="block text-xs font-semibold text-[#5A4F47] mb-1">Display Label (optional)</label>
          <input
            value={label}
            onChange={(e) => setLabel(e.target.value)}
            placeholder={qrType === 'table' ? 'e.g. Patio Table 5' : 'e.g. Counter Standee'}
            className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2 text-sm"
          />
        </div>
        <Button type="submit" loading={generating}>
          <Plus className="h-4 w-4" /> Generate QR
        </Button>
      </form>

      {error && <ErrorBanner message={error} onRetry={load} />}

      {loading ? (
        <div className="h-56 rounded-2xl border border-[#E6DFD5] bg-white animate-pulse" />
      ) : codes.length === 0 ? (
        <div className="rounded-2xl border border-[#E6DFD5] bg-white p-12 text-center">
          <QrCode className="h-10 w-10 text-[#C9BEB2] mx-auto mb-3" />
          <p className="font-semibold">No QR codes generated</p>
        </div>
      ) : (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4">
          {codes.map((qr) => {
            const imgSrc = `${API_ORIGIN}${qr.image_url}`;
            return (
              <div key={qr.id} className="rounded-2xl border border-[#E6DFD5] bg-white p-4 flex flex-col items-center text-center gap-3">
                <div className="flex w-full items-center justify-between">
                  <span className="text-[11px] font-bold uppercase tracking-wider text-[#6E6259]">
                    {qr.qr_type === 'table' ? `Table ${qr.table_number}` : 'Restaurant'}
                  </span>
                  <span className={`rounded-full px-2 py-0.5 text-[10px] font-semibold ${qr.is_active ? 'bg-[#E9F5EE] text-[#2E6F4E]' : 'bg-red-50 text-red-700'}`}>
                    {qr.is_active ? 'Active' : 'Inactive'}
                  </span>
                </div>
                <img
                  src={imgSrc}
                  alt={qr.label}
                  className={`h-40 w-40 rounded-xl border border-[#EFEAE2] p-2 bg-white ${!qr.is_active ? 'opacity-40 grayscale' : ''}`}
                />
                <div>
                  <p className="font-bold text-sm text-[#1F1A17]">{qr.label}</p>
                  <p className="text-[11px] text-[#6E6259]">{qr.scan_count} scans</p>
                </div>
                <div className="flex items-center justify-center gap-1.5 w-full pt-2 border-t border-[#EFEAE2]">
                  <a href={imgSrc} download={`orderyar-${qr.label.toLowerCase().replace(/\s+/g, '-')}.png`}>
                    <Button variant="outline" size="sm">
                      <Download className="h-3.5 w-3.5" /> PNG
                    </Button>
                  </a>
                  <Button variant="outline" size="sm" onClick={() => handlePrint(qr)}>
                    <Printer className="h-3.5 w-3.5" />
                  </Button>
                  {qr.is_active && (
                    <Button variant="ghost" size="sm" onClick={() => handleDeactivate(qr)} title="Deactivate">
                      <Ban className="h-3.5 w-3.5 text-red-600" />
                    </Button>
                  )}
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}
