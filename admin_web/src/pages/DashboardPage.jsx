import { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { AlertTriangle, ArrowRight, Banknote, CheckCircle2, Clock, History, RefreshCw, ShoppingBag, TrendingUp } from 'lucide-react';
import { Area, AreaChart, Bar, BarChart, CartesianGrid, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts';
import {
  fetchActivityLogs,
  fetchAllOrders,
  fetchBestSellingItems,
  fetchDailySales,
  fetchInventory,
  fetchTotalOrdersReport,
} from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import { ErrorBanner, OrderStatusBadge } from '../components/common/StatusAndErrors.jsx';
import { extractApiError, formatDateTime, formatPKR } from '../utils/formatters.js';

export default function DashboardPage() {
  const [totals, setTotals] = useState(null);
  const [daily, setDaily] = useState(null);
  const [bestSellers, setBestSellers] = useState([]);
  const [recentOrders, setRecentOrders] = useState([]);
  const [lowStockItems, setLowStockItems] = useState([]);
  const [recentActivity, setRecentActivity] = useState([]);
  const [rangeDays, setRangeDays] = useState(7);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const [t, d, b, o, l, a] = await Promise.all([
        fetchTotalOrdersReport(),
        fetchDailySales(rangeDays),
        fetchBestSellingItems(5),
        fetchAllOrders({ limit: 6 }),
        fetchInventory({ lowStockOnly: true }),
        fetchActivityLogs({ limit: 6 }).catch(() => ({ items: [] })),
      ]);
      setTotals(t);
      setDaily(d);
      setBestSellers(b);
      setRecentOrders(o);
      setLowStockItems(l);
      setRecentActivity(a?.items || []);
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setLoading(false);
    }
  }, [rangeDays]);

  useEffect(() => {
    load();
  }, [load]);

  const pending = totals?.status_breakdown?.Pending ?? 0;
  const completed = totals?.status_breakdown?.Completed ?? 0;
  const recentAiCount = recentOrders.filter((o) => o.source === 'ai_agent').length;

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold">Dashboard Overview</h1>
          <p className="text-sm text-[#6E6259]">Live metrics from shared FastAPI + MongoDB backend.</p>
        </div>
        <div className="flex items-center gap-2">
          <select value={rangeDays} onChange={(e) => setRangeDays(Number(e.target.value))} className="rounded-lg border border-[#E6DFD5] bg-white px-3 py-1.5 text-xs font-semibold">
            <option value={7}>Last 7 days</option>
            <option value={14}>Last 14 days</option>
            <option value={30}>Last 30 days</option>
          </select>
          <Button variant="outline" size="sm" loading={loading} onClick={load}>
            <RefreshCw className="h-3.5 w-3.5" /> Refresh
          </Button>
        </div>
      </div>

      {error && <ErrorBanner message={error} onRetry={load} />}

      <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <Kpi label="Total Revenue" value={totals ? formatPKR(totals.total_revenue) : '—'} icon={Banknote} sub={totals ? `Avg ${formatPKR(totals.average_order_value)}` : ''} />
        <Kpi label="Total Orders" value={totals ? String(totals.total_orders) : '—'} icon={ShoppingBag} sub={`${recentAiCount} AI-assisted in recent ${recentOrders.length}`} />
        <Kpi label="Pending Orders" value={totals ? String(pending) : '—'} icon={Clock} sub="Awaiting kitchen prep" />
        <Kpi label="Completed Orders" value={totals ? String(completed) : '—'} icon={CheckCircle2} sub="Fulfilled orders" />
      </div>

      <div className="grid gap-6 xl:grid-cols-12">
        <div className="xl:col-span-7 rounded-2xl border border-[#E6DFD5] bg-white p-5">
          <div className="flex items-center justify-between mb-4">
            <div>
              <h2 className="text-base font-bold">Sales Revenue</h2>
              <p className="text-xs text-[#6E6259]">{daily ? formatPKR(daily.total_revenue) : '—'} total</p>
            </div>
            <TrendingUp className="h-4 w-4 text-[#2E6F4E]" />
          </div>
          <div className="h-64">
            {daily?.entries?.length ? (
              <ResponsiveContainer width="100%" height="100%">
                <AreaChart data={daily.entries}>
                  <CartesianGrid strokeDasharray="3 3" stroke="#EFEAE2" />
                  <XAxis dataKey="period" tick={{ fontSize: 11, fill: '#6E6259' }} />
                  <YAxis tick={{ fontSize: 11, fill: '#6E6259' }} />
                  <Tooltip formatter={(v) => [formatPKR(v), 'Revenue']} />
                  <Area type="monotone" dataKey="revenue" stroke="#C84B28" strokeWidth={2.5} fill="#C84B28" fillOpacity={0.14} />
                </AreaChart>
              </ResponsiveContainer>
            ) : (
              <div className="h-full flex items-center justify-center text-sm text-[#6E6259]">No sales data yet.</div>
            )}
          </div>
        </div>

        <div className="xl:col-span-5 rounded-2xl border border-[#E6DFD5] bg-white p-5">
          <h2 className="text-base font-bold mb-1">Popular Food Items</h2>
          <p className="text-xs text-[#6E6259] mb-4">Top dishes by quantity sold</p>
          <div className="h-64">
            {bestSellers.length ? (
              <ResponsiveContainer width="100%" height="100%">
                <BarChart data={bestSellers} layout="vertical" margin={{ left: 8, right: 16 }}>
                  <CartesianGrid strokeDasharray="3 3" stroke="#EFEAE2" horizontal={false} />
                  <XAxis type="number" allowDecimals={false} tick={{ fontSize: 11, fill: '#6E6259' }} />
                  <YAxis type="category" dataKey="name" width={120} tick={{ fontSize: 11, fill: '#1F1A17' }} />
                  <Tooltip formatter={(v) => [`${v} sold`, 'Quantity']} />
                  <Bar dataKey="quantity_sold" fill="#1B1714" radius={[0, 6, 6, 0]} />
                </BarChart>
              </ResponsiveContainer>
            ) : (
              <div className="h-full flex items-center justify-center text-sm text-[#6E6259]">No orders yet.</div>
            )}
          </div>
        </div>
      </div>

      <div className="grid gap-6 xl:grid-cols-12">
        <div className="xl:col-span-8 rounded-2xl border border-[#E6DFD5] bg-white overflow-hidden">
          <div className="flex items-center justify-between px-5 py-4 border-b border-[#EFEAE2]">
            <h2 className="text-base font-bold">Recent Orders</h2>
            <Link to="/orders" className="inline-flex items-center gap-1 text-xs font-semibold text-[#C84B28] hover:underline">
              Manage orders <ArrowRight className="h-3.5 w-3.5" />
            </Link>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead className="bg-[#FAF8F5] text-left text-xs font-semibold text-[#6E6259]">
                <tr>
                  <th className="px-5 py-3">Order #</th>
                  <th className="px-5 py-3">Customer</th>
                  <th className="px-5 py-3">Total</th>
                  <th className="px-5 py-3">Status</th>
                  <th className="px-5 py-3">Placed</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#EFEAE2]">
                {recentOrders.map((o) => (
                  <tr key={o.id}>
                    <td className="px-5 py-3 font-semibold">
                      <div className="flex items-center gap-2">
                        <Link to={`/orders/${o.order_number}`} className="hover:text-[#C84B28] hover:underline">
                          {o.order_number}
                        </Link>
                        {o.source === 'ai_agent' && (
                          <span className="rounded-full bg-[#FCECE7] px-2 py-0.5 text-[10px] font-bold text-[#C84B28]">
                            AI
                          </span>
                        )}
                      </div>
                    </td>
                    <td className="px-5 py-3 text-[#5A4F47]">{o.customer?.name}</td>
                    <td className="px-5 py-3 font-semibold">{formatPKR(o.total)}</td>
                    <td className="px-5 py-3"><OrderStatusBadge status={o.status} /></td>
                    <td className="px-5 py-3 text-xs text-[#6E6259]">{formatDateTime(o.created_at)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>

        <div className="xl:col-span-4 rounded-2xl border border-[#E6DFD5] bg-white overflow-hidden">
          <div className="flex items-center justify-between px-5 py-4 border-b border-[#EFEAE2]">
            <h2 className="text-base font-bold inline-flex items-center gap-2">
              <AlertTriangle className="h-4 w-4 text-[#D98A1C]" /> Low-Stock Alerts
            </h2>
            <Link to="/inventory" className="text-xs font-semibold text-[#C84B28] hover:underline">
              Adjust →
            </Link>
          </div>
          <div className="divide-y divide-[#EFEAE2]">
            {lowStockItems.length === 0 ? (
              <p className="px-5 py-8 text-center text-sm text-[#6E6259]">All items are well stocked.</p>
            ) : (
              lowStockItems.slice(0, 6).map((item) => (
                <div key={item.id} className="px-5 py-3 flex items-center justify-between gap-2 text-sm">
                  <span className="font-medium text-[#1F1A17] truncate">{item.menu_item_name}</span>
                  <span className={`shrink-0 rounded-full px-2.5 py-0.5 text-xs font-bold ${item.stock_quantity === 0 ? 'bg-red-50 text-red-700' : 'bg-[#FFF5E5] text-[#B36B08]'}`}>
                    {item.stock_quantity === 0 ? 'Out of Stock' : `${item.stock_quantity} left`}
                  </span>
                </div>
              ))
            )}
          </div>
        </div>
      </div>

      <div className="rounded-2xl border border-[#E6DFD5] bg-white overflow-hidden">
        <div className="flex items-center justify-between px-5 py-4 border-b border-[#EFEAE2]">
          <h2 className="text-base font-bold inline-flex items-center gap-2">
            <History className="h-4 w-4 text-[#C84B28]" /> Recent Activity
          </h2>
          <Link to="/activity" className="text-xs font-semibold text-[#C84B28] hover:underline">
            View full log →
          </Link>
        </div>
        <div className="divide-y divide-[#EFEAE2]">
          {recentActivity.length === 0 ? (
            <p className="px-5 py-6 text-center text-sm text-[#6E6259]">
              No activity recorded yet. Changes will appear here with timestamps once the latest backend is deployed.
            </p>
          ) : (
            recentActivity.map((entry) => (
              <div key={entry.id} className="px-5 py-3 flex flex-col sm:flex-row sm:items-center justify-between gap-1.5 text-sm">
                <div className="min-w-0">
                  <p className="font-medium text-[#1F1A17] truncate">{entry.summary}</p>
                  <p className="text-xs text-[#6E6259]">
                    {entry.actor_name} · <span className="capitalize">{entry.module}</span>
                  </p>
                </div>
                <span className="text-xs text-[#8E8278] shrink-0">{formatDateTime(entry.created_at)}</span>
              </div>
            ))
          )}
        </div>
      </div>
    </div>
  );
}

function Kpi({ label, value, icon: Icon, sub }) {
  return (
    <div className="rounded-2xl border border-[#E6DFD5] bg-white p-5 space-y-2.5">
      <div className="flex items-center justify-between">
        <span className="text-xs font-semibold uppercase tracking-[0.08em] text-[#6E6259]">{label}</span>
        <span className="flex h-9 w-9 items-center justify-center rounded-xl bg-[#F6F5F3]"><Icon className="h-4 w-4" /></span>
      </div>
      <p className="text-2xl font-bold">{value}</p>
      {sub && <div className="text-xs text-[#6E6259]">{sub}</div>}
    </div>
  );
}
