import { useCallback, useEffect, useState } from 'react';
import { Check, Info, Minus, RefreshCw } from 'lucide-react';
import { fetchCurrentSubscription, fetchSubscriptionPlans, updateSubscription } from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import Dialog from '../components/common/Dialog.jsx';
import { ErrorBanner } from '../components/common/StatusAndErrors.jsx';
import { useToast } from '../context/ToastContext.jsx';
import { extractApiError, formatDateTime, formatPKR } from '../utils/formatters.js';

const LABELS = {
  digital_menu: 'Digital menu',
  order_management: 'Order management',
  order_tracking: 'Order status tracking',
  basic_reports: 'Basic sales reports',
  ai_ordering_assistant: 'AI ordering assistant',
  smart_recommendations: 'Budget & stock alternatives',
  inventory_monitoring: 'Inventory monitoring',
  advanced_reports: 'Advanced reports',
  multi_branch_support: 'Multi-branch support (roadmap)',
};

export default function SubscriptionPage() {
  const toast = useToast();
  const [plans, setPlans] = useState([]);
  const [current, setCurrent] = useState(null);
  const [pending, setPending] = useState(null);
  const [saving, setSaving] = useState(false);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const [p, s] = await Promise.all([fetchSubscriptionPlans(), fetchCurrentSubscription()]);
      setPlans(p); setCurrent(s);
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => { load(); }, [load]);

  const confirm = async () => {
    if (!pending) return;
    setSaving(true);
    try {
      const upd = await updateSubscription({ plan_tier: pending.plan_tier, status: pending.status, trial_days: 14 });
      setCurrent(upd); setPending(null);
      toast.success(`Simulated ${upd.plan_tier} plan (${upd.status}) updated.`);
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setSaving(false);
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <div><h1 className="text-2xl font-bold">Subscription Management</h1><p className="text-sm text-[#6E6259]">Simulated SaaS tiers stored in MongoDB.</p></div>
        <Button variant="outline" size="sm" loading={loading} onClick={load}><RefreshCw className="h-3.5 w-3.5" /> Refresh</Button>
      </div>
      <div className="flex gap-2.5 rounded-xl border border-[#F0D3A0] bg-[#FFF5E5]/70 px-4 py-3 text-xs text-[#7A4B06]">
        <Info className="h-4 w-4 shrink-0 mt-0.5" />
        <span><strong>Simulated Billing:</strong> No real payment gateway is connected. Changes persist in MongoDB for FYP demonstration.</span>
      </div>
      {error && <ErrorBanner message={error} onRetry={load} />}
      {current && (
        <div className="rounded-2xl bg-[#1B1714] p-6 text-white">
          <p className="text-xs font-semibold uppercase tracking-[0.14em] text-[#F4A261]">Current Plan · {current.status} (Simulated)</p>
          <h2 className="text-2xl font-bold mt-1">{current.plan_tier} — {formatPKR(current.monthly_price_pkr)} / month</h2>
          <p className="text-xs text-[#CFC6BC] mt-1">Updated {formatDateTime(current.updated_at)}</p>
        </div>
      )}
      <div className="grid gap-6 lg:grid-cols-3">
        {plans.map((p) => {
          const isCurrent = current?.plan_tier === p.plan_tier;
          const isActive = isCurrent && current?.status === 'active';
          return (
            <div key={p.plan_tier} className={`flex flex-col rounded-2xl border bg-white p-6 ${isCurrent ? 'border-[#C84B28] ring-1 ring-[#C84B28]' : 'border-[#E6DFD5]'}`}>
              <h3 className="text-lg font-bold">{p.plan_tier}</h3>
              <p className="text-3xl font-bold mt-3">{formatPKR(p.monthly_price_pkr)} <span className="text-xs font-normal text-[#6E6259]">/ mo</span></p>
              <ul className="mt-5 space-y-2 flex-1 text-sm">
                {Object.entries(LABELS).map(([k, lbl]) => {
                  const ok = Boolean(p.features?.[k]);
                  return <li key={k} className={`flex items-center gap-2 ${ok ? 'text-[#1F1A17]' : 'text-[#9A8E83]'}`}>{ok ? <Check className="h-4 w-4 text-[#2E6F4E]" /> : <Minus className="h-4 w-4 text-[#CFC6BC]" />}<span>{lbl}</span></li>;
                })}
              </ul>
              <div className="mt-6 space-y-2">
                <Button className="w-full" disabled={isActive} onClick={() => setPending({ plan_tier: p.plan_tier, status: 'active' })}>{isActive ? 'Active Plan' : `Activate ${p.plan_tier} (Simulated)`}</Button>
                <Button className="w-full" variant="outline" size="sm" onClick={() => setPending({ plan_tier: p.plan_tier, status: 'trial' })}>Start 14-Day Trial</Button>
              </div>
            </div>
          );
        })}
      </div>
      <Dialog open={Boolean(pending)} onClose={() => setPending(null)} title={`Confirm Simulated ${pending?.status === 'trial' ? 'Trial' : 'Activation'}`} footer={<><Button variant="ghost" onClick={() => setPending(null)}>Cancel</Button><Button loading={saving} onClick={confirm}>Confirm</Button></>}>
        <p className="text-sm text-[#5A4F47]">Switch to <strong>{pending?.plan_tier}</strong> ({pending?.status})? No real payment will be charged.</p>
      </Dialog>
    </div>
  );
}
