import { useCallback, useEffect, useState } from 'react';
import {
  Boxes,
  ClipboardList,
  Clock,
  Download,
  History,
  KeyRound,
  QrCode,
  RefreshCw,
  Search,
  ShieldAlert,
  TicketPercent,
  UploadCloud,
  UtensilsCrossed,
} from 'lucide-react';
import { fetchActivityLogs } from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import { ErrorBanner } from '../components/common/StatusAndErrors.jsx';
import { extractApiError } from '../utils/formatters.js';

const MODULES = [
  { key: '', label: 'All Activity' },
  { key: 'orders', label: 'Orders' },
  { key: 'cancellations', label: 'Cancellations' },
  { key: 'menu', label: 'Menu & AR' },
  { key: 'inventory', label: 'Inventory' },
  { key: 'vouchers', label: 'Vouchers' },
  { key: 'qr', label: 'QR Codes' },
  { key: 'uploads', label: 'Uploads' },
  { key: 'auth', label: 'Sign-Ins' },
];

const MODULE_META = {
  orders: { icon: ClipboardList, badge: 'bg-blue-50 text-blue-700', label: 'Orders' },
  cancellations: { icon: ShieldAlert, badge: 'bg-red-50 text-red-700', label: 'Cancellations' },
  menu: { icon: UtensilsCrossed, badge: 'bg-[#FFF1EC] text-[#C84B28]', label: 'Menu & AR' },
  inventory: { icon: Boxes, badge: 'bg-[#FFF5E5] text-[#B36B08]', label: 'Inventory' },
  vouchers: { icon: TicketPercent, badge: 'bg-purple-50 text-purple-700', label: 'Vouchers' },
  qr: { icon: QrCode, badge: 'bg-teal-50 text-teal-700', label: 'QR Codes' },
  uploads: { icon: UploadCloud, badge: 'bg-emerald-50 text-emerald-700', label: 'Uploads' },
  auth: { icon: KeyRound, badge: 'bg-stone-100 text-stone-700', label: 'Auth' },
};

function formatFullTimestamp(iso) {
  if (!iso) return '—';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return String(iso);
  return d.toLocaleString('en-PK', {
    year: 'numeric',
    month: 'short',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
  });
}

function formatRelative(iso) {
  if (!iso) return '';
  const diffSec = Math.max(0, Math.floor((Date.now() - new Date(iso).getTime()) / 1000));
  if (diffSec < 60) return `${diffSec}s ago`;
  const diffMin = Math.floor(diffSec / 60);
  if (diffMin < 60) return `${diffMin}m ago`;
  const diffHr = Math.floor(diffMin / 60);
  if (diffHr < 24) return `${diffHr}h ago`;
  return `${Math.floor(diffHr / 24)}d ago`;
}

const PAGE_SIZE = 30;

export default function ActivityLogPage() {
  const [items, setItems] = useState([]);
  const [total, setTotal] = useState(0);
  const [moduleFilter, setModuleFilter] = useState('');
  const [search, setSearch] = useState('');
  const [appliedSearch, setAppliedSearch] = useState('');
  const [loading, setLoading] = useState(true);
  const [loadingMore, setLoadingMore] = useState(false);
  const [error, setError] = useState('');

  const load = useCallback(async (skip = 0, append = false) => {
    if (append) setLoadingMore(true);
    else setLoading(true);
    setError('');
    try {
      const data = await fetchActivityLogs({
        module: moduleFilter || undefined,
        search: appliedSearch || undefined,
        limit: PAGE_SIZE,
        skip,
      });
      setItems((prev) => (append ? [...prev, ...(data.items || [])] : data.items || []));
      setTotal(Number(data.total || 0));
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setLoading(false);
      setLoadingMore(false);
    }
  }, [moduleFilter, appliedSearch]);

  useEffect(() => {
    load(0, false);
  }, [load]);

  const handleSearchSubmit = (e) => {
    e.preventDefault();
    setAppliedSearch(search.trim());
  };

  const handleExportCsv = () => {
    const header = ['Timestamp', 'Module', 'Action', 'Actor', 'Role', 'Summary'];
    const escapeCell = (val) => `"${String(val ?? '').replace(/"/g, '""')}"`;
    const rows = items.map((row) =>
      [
        formatFullTimestamp(row.created_at),
        row.module,
        row.action,
        row.actor_name,
        row.actor_role,
        row.summary,
      ]
        .map(escapeCell)
        .join(',')
    );
    const blob = new Blob([[header.join(','), ...rows].join('\n')], { type: 'text/csv;charset=utf-8;' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `orderyar-activity-log-${new Date().toISOString().slice(0, 10)}.csv`;
    a.click();
    URL.revokeObjectURL(url);
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-bold inline-flex items-center gap-2.5">
            <History className="h-6 w-6 text-[#C84B28]" /> Activity Log
          </h1>
          <p className="text-sm text-[#6E6259]">
            Readable, timestamped history of orders, menu changes, stock edits, approvals, and sign-ins.
          </p>
        </div>
        <div className="flex items-center gap-2">
          <Button variant="outline" size="sm" onClick={handleExportCsv} disabled={items.length === 0}>
            <Download className="h-4 w-4" /> Export CSV
          </Button>
          <Button variant="outline" size="sm" onClick={() => load(0, false)} loading={loading}>
            <RefreshCw className="h-4 w-4" /> Refresh
          </Button>
        </div>
      </div>

      <div className="rounded-2xl border border-[#E6DFD5] bg-white p-4 space-y-3">
        <form onSubmit={handleSearchSubmit} className="flex flex-wrap gap-2">
          <div className="relative flex-1 min-w-[220px]">
            <Search className="h-4 w-4 text-[#8E8278] absolute left-3 top-1/2 -translate-y-1/2" />
            <input
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              placeholder="Search activity, order number, dish name, or user..."
              className="w-full rounded-xl border border-[#E6DFD5] pl-9 pr-3 py-2 text-sm focus:border-[#C84B28] focus:outline-none"
            />
          </div>
          <Button type="submit" size="sm">Search</Button>
          {appliedSearch && (
            <Button
              type="button"
              variant="ghost"
              size="sm"
              onClick={() => {
                setSearch('');
                setAppliedSearch('');
              }}
            >
              Clear
            </Button>
          )}
        </form>

        <div className="flex flex-wrap gap-1.5">
          {MODULES.map((m) => (
            <button
              key={m.key || 'all'}
              type="button"
              onClick={() => setModuleFilter(m.key)}
              className={`rounded-full px-3 py-1 text-xs font-semibold transition-colors ${
                moduleFilter === m.key
                  ? 'bg-[#1B1714] text-white'
                  : 'bg-[#F3ECE1] text-[#5A4F47] hover:bg-[#E6DFD5]'
              }`}
            >
              {m.label}
            </button>
          ))}
        </div>
      </div>

      {error && <ErrorBanner message={error} onRetry={() => load(0, false)} />}

      <div className="rounded-2xl border border-[#E6DFD5] bg-white overflow-hidden">
        <div className="flex items-center justify-between px-5 py-3.5 border-b border-[#EFEAE2] bg-[#FAF8F5]">
          <span className="text-xs font-bold uppercase tracking-[0.08em] text-[#6E6259]">
            Showing {items.length} of {total} events
          </span>
        </div>

        {loading ? (
          <div className="px-5 py-12 text-center text-sm text-[#6E6259]">Loading activity log...</div>
        ) : items.length === 0 ? (
          <div className="px-5 py-12 text-center space-y-2">
            <History className="h-8 w-8 mx-auto text-[#C7BDB2]" />
            <p className="text-sm font-semibold text-[#1F1A17]">No activity logged yet</p>
            <p className="text-xs text-[#6E6259] max-w-md mx-auto">
              Actions such as order updates, stock changes, menu edits, voucher changes, and admin sign-ins will appear here automatically.
            </p>
          </div>
        ) : (
          <div className="divide-y divide-[#EFEAE2]">
            {items.map((entry) => {
              const meta = MODULE_META[entry.module] || {
                icon: History,
                badge: 'bg-stone-100 text-stone-700',
                label: entry.module,
              };
              const Icon = meta.icon;
              return (
                <div key={entry.id} className="px-5 py-4 flex flex-col sm:flex-row sm:items-center gap-3 hover:bg-[#FAF8F5] transition-colors">
                  <div className={`flex h-9 w-9 shrink-0 items-center justify-center rounded-xl ${meta.badge}`}>
                    <Icon className="h-4 w-4" />
                  </div>
                  <div className="flex-1 min-w-0 space-y-1">
                    <p className="text-sm font-semibold text-[#1F1A17] leading-snug">{entry.summary}</p>
                    <div className="flex flex-wrap items-center gap-x-2.5 gap-y-1 text-xs text-[#6E6259]">
                      <span className={`rounded-full px-2 py-0.5 text-[11px] font-semibold ${meta.badge}`}>
                        {meta.label}
                      </span>
                      <span>
                        by <strong className="text-[#1F1A17]">{entry.actor_name}</strong>{' '}
                        <span className="capitalize">({entry.actor_role})</span>
                      </span>
                      {entry.entity_id && (
                        <span className="font-mono text-[11px] text-[#8E8278]">#{entry.entity_id}</span>
                      )}
                    </div>
                  </div>
                  <div className="sm:text-right shrink-0 space-y-0.5">
                    <p className="text-xs font-medium text-[#1F1A17] inline-flex items-center gap-1 sm:justify-end">
                      <Clock className="h-3.5 w-3.5 text-[#8E8278]" />
                      {formatFullTimestamp(entry.created_at)}
                    </p>
                    <p className="text-[11px] text-[#8E8278]">{formatRelative(entry.created_at)}</p>
                  </div>
                </div>
              );
            })}
          </div>
        )}

        {items.length < total && !loading && (
          <div className="px-5 py-4 border-t border-[#EFEAE2] text-center">
            <Button variant="outline" size="sm" loading={loadingMore} onClick={() => load(items.length, true)}>
              Load More ({total - items.length} remaining)
            </Button>
          </div>
        )}
      </div>
    </div>
  );
}
