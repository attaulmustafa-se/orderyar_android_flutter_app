import { useCallback, useEffect, useState } from 'react';
import { Download, FileText, RefreshCw } from 'lucide-react';
import {
  Area,
  AreaChart,
  Bar,
  BarChart,
  CartesianGrid,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from 'recharts';
import {
  downloadSalesReportPdf,
  fetchAllOrders,
  fetchBestSellingItems,
  fetchDailySales,
  fetchMonthlySales,
  fetchTotalOrdersReport,
} from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import { CardSkeleton } from '../components/common/Skeleton.jsx';
import { ErrorBanner } from '../components/common/StatusAndErrors.jsx';
import { useToast } from '../context/ToastContext.jsx';
import { downloadCsv } from '../utils/exportCsv.js';
import { extractApiError, formatPKR } from '../utils/formatters.js';

export default function ReportsPage() {
  const toast = useToast();
  const [daily, setDaily] = useState(null);
  const [weekly, setWeekly] = useState(null);
  const [monthly, setMonthly] = useState(null);
  const [totals, setTotals] = useState(null);
  const [best, setBest] = useState([]);
  const [sourceStats, setSourceStats] = useState({ aiCount: 0, aiRev: 0, cartCount: 0, cartRev: 0 });
  const [pdfPeriod, setPdfPeriod] = useState('monthly');
  const [includeAi, setIncludeAi] = useState(true);
  const [exportingPdf, setExportingPdf] = useState(false);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const [d, w, m, t, b, allOrders] = await Promise.all([
        fetchDailySales(14),
        fetchDailySales(7),
        fetchMonthlySales(6),
        fetchTotalOrdersReport(),
        fetchBestSellingItems(10),
        fetchAllOrders({ limit: 200 }),
      ]);
      setDaily(d);
      setWeekly(w);
      setMonthly(m);
      setTotals(t);
      setBest(b);
      const ai = allOrders.filter((o) => o.source === 'ai_agent');
      const cart = allOrders.filter((o) => o.source !== 'ai_agent');
      setSourceStats({
        aiCount: ai.length,
        aiRev: ai.reduce((s, o) => s + Number(o.total || 0), 0),
        cartCount: cart.length,
        cartRev: cart.reduce((s, o) => s + Number(o.total || 0), 0),
      });
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  const maxRev = Math.max(1, ...best.map((i) => i.total_revenue));

  const exportReportCsv = () => {
    downloadCsv(
      `orderyar-sales-report-${new Date().toISOString().slice(0, 10)}.csv`,
      ['Section', 'Period / Dish', 'Orders / Qty Sold', 'Revenue (PKR)'],
      [
        ...(daily?.entries || []).map((e) => ['Daily (14d)', e.period, e.order_count ?? e.orders ?? '', e.revenue]),
        ...(monthly?.entries || []).map((e) => ['Monthly (6m)', e.period, e.order_count ?? e.orders ?? '', e.revenue]),
        ...best.map((i) => ['Best-Selling', i.name, i.quantity_sold, i.total_revenue]),
      ]
    );
  };

  const handleExportPdf = async () => {
    setExportingPdf(true);
    try {
      const filename = await downloadSalesReportPdf(pdfPeriod, includeAi);
      toast.success(`Downloaded ${filename}`);
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setExportingPdf(false);
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-bold">Sales Reports</h1>
          <p className="text-sm text-[#6E6259]">
            Daily, weekly, and monthly revenue aggregations from MongoDB.
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <Button variant="outline" size="sm" disabled={loading || (!daily && !best.length)} onClick={exportReportCsv}>
            <Download className="h-3.5 w-3.5" /> Export CSV
          </Button>
          <Button variant="outline" size="sm" loading={loading} onClick={load}>
            <RefreshCw className="h-3.5 w-3.5" /> Refresh
          </Button>
        </div>
      </div>

      <div className="rounded-2xl border border-[#E6DFD5] bg-[#1B1714] p-5 text-white flex flex-wrap items-center justify-between gap-4">
        <div className="flex items-start gap-3">
          <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-[#C84B28]">
            <FileText className="h-5 w-5" />
          </span>
          <div>
            <p className="text-sm font-bold">Official Branded PDF Sales Report</p>
            <p className="text-xs text-[#CFC6BC]">
              Generates an executive 2-page PDF with KPI summary, vector revenue/channel/status graphs, top dishes &amp; sign-off block.
            </p>
          </div>
        </div>
        <div className="flex flex-wrap items-center gap-3">
          <label className="inline-flex items-center gap-1.5 text-xs font-medium text-[#F3ECE1] cursor-pointer select-none">
            <input
              type="checkbox"
              checked={includeAi}
              onChange={(e) => setIncludeAi(e.target.checked)}
              className="h-3.5 w-3.5 accent-[#F4A261]"
            />
            AI Insights
          </label>
          <select
            aria-label="PDF report period"
            value={pdfPeriod}
            onChange={(e) => setPdfPeriod(e.target.value)}
            className="rounded-xl border border-white/20 bg-white/10 px-3 py-2 text-xs font-semibold text-white focus:border-[#F4A261] focus:outline-none"
          >
            <option value="weekly" className="text-[#1F1A17]">Weekly (Last 7 Days)</option>
            <option value="monthly" className="text-[#1F1A17]">Monthly (Last 30 Days)</option>
            <option value="bimonthly" className="text-[#1F1A17]">Bimonthly (Last 60 Days)</option>
            <option value="yearly" className="text-[#1F1A17]">Yearly (Last 12 Months)</option>
          </select>
          <Button size="sm" loading={exportingPdf} onClick={handleExportPdf}>
            <Download className="h-3.5 w-3.5" /> Download Official PDF
          </Button>
        </div>
      </div>

      {error && <ErrorBanner message={error} onRetry={load} />}

      {loading && !totals && (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          <CardSkeleton />
          <CardSkeleton />
          <CardSkeleton />
          <CardSkeleton />
        </div>
      )}

      {totals && (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          <div className="rounded-2xl border border-[#E6DFD5] bg-white p-5">
            <p className="text-xs font-semibold text-[#6E6259]">Weekly Sales (7d)</p>
            <p className="text-2xl font-bold mt-1">{formatPKR(weekly?.total_revenue ?? 0)}</p>
            <p className="text-xs text-[#6E6259] mt-0.5">{weekly?.total_orders ?? 0} orders</p>
          </div>
          <div className="rounded-2xl border border-[#E6DFD5] bg-white p-5">
            <p className="text-xs font-semibold text-[#6E6259]">Total Revenue</p>
            <p className="text-2xl font-bold mt-1">{formatPKR(totals.total_revenue)}</p>
            <p className="text-xs text-[#6E6259] mt-0.5">{totals.total_orders} total orders</p>
          </div>
          <div className="rounded-2xl border border-[#E6DFD5] bg-white p-5">
            <p className="text-xs font-semibold text-[#6E6259]">Avg Order Value</p>
            <p className="text-2xl font-bold mt-1">{formatPKR(totals.average_order_value)}</p>
          </div>
          <div className="rounded-2xl border border-[#E6DFD5] bg-white p-5">
            <p className="text-xs font-semibold text-[#6E6259]">AI-Assisted Orders</p>
            <p className="text-2xl font-bold mt-1 text-[#C84B28]">{sourceStats.aiCount}</p>
            <p className="text-xs text-[#6E6259] mt-0.5">
              {formatPKR(sourceStats.aiRev)} · vs {sourceStats.cartCount} cart ({formatPKR(sourceStats.cartRev)})
            </p>
          </div>
        </div>
      )}

      <div className="grid gap-6 xl:grid-cols-2">
        <div className="rounded-2xl border border-[#E6DFD5] bg-white p-5">
          <h2 className="text-base font-bold mb-1">Daily Sales Trend (14 days)</h2>
          <p className="text-xs text-[#6E6259] mb-4">
            {daily ? `${daily.total_orders} orders · ${formatPKR(daily.total_revenue)}` : '—'}
          </p>
          <div className="h-64">
            {daily?.entries?.length ? (
              <ResponsiveContainer width="100%" height="100%">
                <AreaChart data={daily.entries}>
                  <CartesianGrid strokeDasharray="3 3" stroke="#EFEAE2" />
                  <XAxis dataKey="period" tick={{ fontSize: 11 }} />
                  <YAxis tick={{ fontSize: 11 }} />
                  <Tooltip formatter={(v) => [formatPKR(v), 'Revenue']} />
                  <Area type="monotone" dataKey="revenue" stroke="#C84B28" fill="#C84B28" fillOpacity={0.14} />
                </AreaChart>
              </ResponsiveContainer>
            ) : (
              <p className="h-full flex items-center justify-center text-sm text-[#6E6259]">No data.</p>
            )}
          </div>
        </div>

        <div className="rounded-2xl border border-[#E6DFD5] bg-white p-5">
          <h2 className="text-base font-bold mb-1">Monthly Sales (6 months)</h2>
          <p className="text-xs text-[#6E6259] mb-4">
            {monthly ? `${monthly.total_orders} orders · ${formatPKR(monthly.total_revenue)}` : '—'}
          </p>
          <div className="h-64">
            {monthly?.entries?.length ? (
              <ResponsiveContainer width="100%" height="100%">
                <BarChart data={monthly.entries}>
                  <CartesianGrid strokeDasharray="3 3" stroke="#EFEAE2" />
                  <XAxis dataKey="period" tick={{ fontSize: 11 }} />
                  <YAxis tick={{ fontSize: 11 }} />
                  <Tooltip formatter={(v) => [formatPKR(v), 'Revenue']} />
                  <Bar dataKey="revenue" fill="#1B1714" radius={[6, 6, 0, 0]} />
                </BarChart>
              </ResponsiveContainer>
            ) : (
              <p className="h-full flex items-center justify-center text-sm text-[#6E6259]">No data.</p>
            )}
          </div>
        </div>
      </div>

      <div className="rounded-2xl border border-[#E6DFD5] bg-white overflow-x-auto">
        <div className="px-5 py-4 border-b border-[#EFEAE2]">
          <h2 className="text-base font-bold">Best-Selling Products</h2>
        </div>
        <table className="w-full text-sm">
          <thead className="bg-[#FAF8F5] text-left text-xs font-semibold text-[#6E6259]">
            <tr>
              <th className="px-5 py-3">Rank</th>
              <th className="px-5 py-3">Dish</th>
              <th className="px-5 py-3">Qty Sold</th>
              <th className="px-5 py-3">Revenue</th>
              <th className="px-5 py-3 w-48">Share</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-[#EFEAE2]">
            {best.map((i, idx) => (
              <tr key={i.menu_item_id}>
                <td className="px-5 py-3 font-bold text-[#6E6259]">#{idx + 1}</td>
                <td className="px-5 py-3 font-semibold">{i.name}</td>
                <td className="px-5 py-3">{i.quantity_sold}</td>
                <td className="px-5 py-3 font-semibold">{formatPKR(i.total_revenue)}</td>
                <td className="px-5 py-3">
                  <div className="h-2 rounded-full bg-[#EFEAE2]">
                    <div
                      className="h-2 rounded-full bg-[#C84B28]"
                      style={{ width: `${Math.round((i.total_revenue / maxRev) * 100)}%` }}
                    />
                  </div>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </div>
  );
}
