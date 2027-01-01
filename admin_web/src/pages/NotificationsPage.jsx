import { useEffect, useState } from 'react';
import { BellRing, Gift, Loader2, Megaphone, Send } from 'lucide-react';
import { broadcastNotification, fetchNotificationCampaigns } from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import { useToast } from '../context/ToastContext.jsx';
import { extractApiError, formatDateTime } from '../utils/formatters.js';

const PRESETS = [
  {
    label: 'Weekend Sale',
    kind: 'marketing',
    title: 'Weekend Feast — Up to 20% Off!',
    body: 'Treat yourself this weekend at Orderyar Bistro. Fresh Karahi, BBQ & Burgers waiting for you!',
    promo_code: '',
  },
  {
    label: 'Loyalty Bonus',
    kind: 'loyalty',
    title: 'Thank You — Loyalty Reward!',
    body: 'We appreciate your continued orders! Apply this voucher on your next order for instant savings.',
    promo_code: 'WELCOME200',
  },
  {
    label: 'Late-Night Deal',
    kind: 'marketing',
    title: 'Late-Night Cravings? Hot Combos Live!',
    body: 'Check our Exclusive Deals section on the Home screen and order your favorite combo in one tap.',
    promo_code: '',
  },
];

export default function NotificationsPage() {
  const toast = useToast();
  const [campaigns, setCampaigns] = useState([]);
  const [loading, setLoading] = useState(true);
  const [sending, setSending] = useState(false);
  const [form, setForm] = useState({
    title: '',
    body: '',
    kind: 'marketing',
    promo_code: '',
  });

  const load = async () => {
    try {
      const rows = await fetchNotificationCampaigns();
      setCampaigns(Array.isArray(rows) ? rows : []);
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => { load(); }, []);

  const handleSend = async (e) => {
    e.preventDefault();
    if (!form.title.trim() || !form.body.trim()) {
      toast.error('Please enter both a notification title and message.');
      return;
    }
    setSending(true);
    try {
      const res = await broadcastNotification({
        title: form.title.trim(),
        body: form.body.trim(),
        kind: form.kind,
        promo_code: form.promo_code.trim() || null,
      });
      toast.success(`Sent to ${res.sent_count} customer(s)!`);
      setForm({ title: '', body: '', kind: 'marketing', promo_code: '' });
      load();
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setSending(false);
    }
  };

  return (
    <div className="space-y-6 max-w-4xl">
      <div>
        <h1 className="text-2xl font-bold flex items-center gap-2">
          <BellRing className="h-6 w-6 text-[#C84B28]" /> Marketing &amp; Loyalty Notifications
        </h1>
        <p className="text-sm text-[#6E6259] mt-1">
          Send instant in-app promotional and loyalty alerts to all active customers. Order-tracking notifications fire automatically when order statuses change.
        </p>
      </div>

      <form onSubmit={handleSend} className="rounded-2xl border border-[#E6DFD5] bg-white p-6 space-y-4 shadow-sm">
        <div className="flex flex-wrap items-center gap-2">
          <span className="text-xs font-semibold text-[#6E6259] mr-1">Quick Templates:</span>
          {PRESETS.map((p) => (
            <button
              key={p.label}
              type="button"
              onClick={() => setForm({ title: p.title, body: p.body, kind: p.kind, promo_code: p.promo_code })}
              className="rounded-full border border-[#E2D9CC] bg-[#FAF8F5] px-3 py-1 text-xs font-semibold text-[#3C332D] hover:border-[#C84B28]"
            >
              {p.label}
            </button>
          ))}
        </div>

        <div className="grid gap-4 md:grid-cols-3">
          <div className="md:col-span-2">
            <label className="text-xs font-semibold uppercase tracking-wide text-[#6E6259]">Title *</label>
            <input
              type="text"
              value={form.title}
              onChange={(e) => setForm((f) => ({ ...f, title: e.target.value }))}
              placeholder="e.g., Weekend Feast — 20% Off!"
              className="mt-1.5 w-full rounded-xl border border-[#DCD4C8] px-3.5 py-2.5 text-sm focus:border-[#C84B28] focus:outline-none"
              required
            />
          </div>
          <div>
            <label className="text-xs font-semibold uppercase tracking-wide text-[#6E6259]">Category</label>
            <select
              value={form.kind}
              onChange={(e) => setForm((f) => ({ ...f, kind: e.target.value }))}
              className="mt-1.5 w-full rounded-xl border border-[#DCD4C8] px-3.5 py-2.5 text-sm focus:border-[#C84B28] focus:outline-none"
            >
              <option value="marketing">Marketing / Promo</option>
              <option value="loyalty">Customer Loyalty</option>
              <option value="system">Announcement</option>
            </select>
          </div>
        </div>

        <div>
          <label className="text-xs font-semibold uppercase tracking-wide text-[#6E6259]">Message *</label>
          <textarea
            rows={3}
            value={form.body}
            onChange={(e) => setForm((f) => ({ ...f, body: e.target.value }))}
            placeholder="Write a concise, exciting message for your customers..."
            className="mt-1.5 w-full rounded-xl border border-[#DCD4C8] px-3.5 py-2.5 text-sm focus:border-[#C84B28] focus:outline-none"
            required
          />
        </div>

        <div className="flex flex-wrap items-end justify-between gap-4">
          <div className="w-60">
            <label className="text-xs font-semibold uppercase tracking-wide text-[#6E6259]">Voucher Code (Optional)</label>
            <input
              type="text"
              value={form.promo_code}
              onChange={(e) => setForm((f) => ({ ...f, promo_code: e.target.value.toUpperCase() }))}
              placeholder="e.g., WELCOME200"
              className="mt-1.5 w-full rounded-xl border border-[#DCD4C8] px-3.5 py-2 text-sm uppercase focus:border-[#C84B28] focus:outline-none"
            />
          </div>
          <Button type="submit" loading={sending}>
            <Send className="h-4 w-4" /> Send to All Customers
          </Button>
        </div>
      </form>

      <div className="rounded-2xl border border-[#E6DFD5] bg-white p-6 shadow-sm">
        <h2 className="text-lg font-bold mb-3">Recent Campaigns</h2>
        {loading ? (
          <div className="py-6 text-sm text-[#6E6259] flex items-center gap-2">
            <Loader2 className="h-4 w-4 animate-spin" /> Loading campaigns...
          </div>
        ) : campaigns.length === 0 ? (
          <p className="text-sm text-[#6E6259]">No broadcast campaigns sent yet.</p>
        ) : (
          <div className="divide-y divide-[#EFECE6]">
            {campaigns.map((c, idx) => (
              <div key={idx} className="py-3 flex items-start justify-between gap-4">
                <div className="flex items-start gap-3">
                  <div className="mt-0.5 rounded-xl bg-[#FCECE7] p-2 text-[#C84B28]">
                    {c.kind === 'loyalty' ? <Gift className="h-4 w-4" /> : <Megaphone className="h-4 w-4" />}
                  </div>
                  <div>
                    <p className="font-semibold text-sm">{c.title}</p>
                    <p className="text-xs text-[#6E6259] mt-0.5">{c.body}</p>
                    <div className="flex flex-wrap gap-2 mt-1.5 text-[11px] text-[#7B6F65]">
                      <span className="rounded-full bg-[#F5F1EB] px-2 py-0.5 font-semibold uppercase">{c.kind}</span>
                      {c.promo_code && <span className="rounded-full bg-[#E9F5EE] text-[#235D3F] px-2 py-0.5 font-semibold">Code: {c.promo_code}</span>}
                      <span>{formatDateTime(c.created_at)}</span>
                    </div>
                  </div>
                </div>
                <span className="text-xs font-bold text-[#1F1A17] shrink-0">{c.recipients} sent</span>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
