import { useCallback, useEffect, useState } from 'react';
import { CheckCircle2, KeyRound, RefreshCw, Save } from 'lucide-react';
import {
  changeAdminPassword,
  fetchApiHealth,
  fetchRestaurantSettings,
  updateRestaurantSettings,
} from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import { CardSkeleton } from '../components/common/Skeleton.jsx';
import { ErrorBanner } from '../components/common/StatusAndErrors.jsx';
import { useToast } from '../context/ToastContext.jsx';
import { extractApiError, formatDateTime } from '../utils/formatters.js';

export default function SettingsPage() {
  const toast = useToast();
  const [settings, setSettings] = useState(null);
  const [health, setHealth] = useState(null);
  const [restaurantName, setRestaurantName] = useState('');
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [currentPassword, setCurrentPassword] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [confirmPassword, setConfirmPassword] = useState('');
  const [changingPwd, setChangingPwd] = useState(false);

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const [s, h] = await Promise.all([fetchRestaurantSettings(), fetchApiHealth()]);
      setSettings(s);
      setHealth(h);
      setRestaurantName(s.restaurant_name);
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  const handleSave = async (e) => {
    e.preventDefault();
    setSaving(true);
    try {
      const updated = await updateRestaurantSettings({
        restaurant_name: restaurantName.trim(),
      });
      setSettings(updated);
      toast.success('Restaurant settings saved to MongoDB.');
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setSaving(false);
    }
  };

  const handleChangePassword = async (e) => {
    e.preventDefault();
    if (newPassword.length < 8) {
      toast.error('New password must be at least 8 characters.');
      return;
    }
    if (newPassword !== confirmPassword) {
      toast.error('New password and confirmation do not match.');
      return;
    }
    setChangingPwd(true);
    try {
      await changeAdminPassword({
        current_password: currentPassword,
        new_password: newPassword,
      });
      setCurrentPassword('');
      setNewPassword('');
      setConfirmPassword('');
      toast.success('Admin password updated successfully.');
    } catch (err) {
      toast.error(extractApiError(err));
    } finally {
      setChangingPwd(false);
    }
  };

  return (
    <div className="max-w-3xl space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-bold text-[#1F1A17]">Restaurant Settings</h1>
          <p className="text-sm text-[#6E6259]">
            Configure single-restaurant identity and inspect live backend health.
          </p>
        </div>
        <Button variant="outline" size="sm" loading={loading} onClick={load}>
          <RefreshCw className="h-3.5 w-3.5" /> Refresh
        </Button>
      </div>

      {error && <ErrorBanner message={error} onRetry={load} />}

      {loading && !settings && <CardSkeleton className="h-56" />}

      {settings && (
        <form onSubmit={handleSave} className="rounded-2xl border border-[#E6DFD5] bg-white p-6 space-y-5">
          <div>
            <label htmlFor="rest-name" className="block text-xs font-semibold text-[#5A4F47] mb-1">
              Restaurant Display Name
            </label>
            <input
              id="rest-name"
              required
              minLength={2}
              maxLength={120}
              value={restaurantName}
              onChange={(e) => setRestaurantName(e.target.value)}
              className="w-full rounded-xl border border-[#E6DFD5] px-3.5 py-2.5 text-sm focus:border-[#C84B28] focus:outline-none"
            />
          </div>

          <div className="grid sm:grid-cols-3 gap-4 text-sm">
            <div className="rounded-xl bg-[#FAF8F5] border border-[#EFEAE2] p-3.5">
              <p className="text-xs text-[#6E6259]">Currency</p>
              <p className="font-bold text-[#1F1A17] mt-0.5">{settings.currency}</p>
            </div>
            <div className="rounded-xl bg-[#FAF8F5] border border-[#EFEAE2] p-3.5">
              <p className="text-xs text-[#6E6259]">Tax Rate (Env)</p>
              <p className="font-bold text-[#1F1A17] mt-0.5">
                {Math.round(settings.tax_rate * 100)}%
              </p>
            </div>
            <div className="rounded-xl bg-[#FAF8F5] border border-[#EFEAE2] p-3.5">
              <p className="text-xs text-[#6E6259]">Active Plan</p>
              <p className="font-bold text-[#1F1A17] mt-0.5">
                {settings.plan_tier} ({settings.status})
              </p>
            </div>
          </div>

          <div className="flex items-center justify-between border-t border-[#EFEAE2] pt-4">
            <span className="text-xs text-[#6E6259]">
              Last updated {formatDateTime(settings.updated_at)}
            </span>
            <Button type="submit" loading={saving}>
              <Save className="h-4 w-4" /> Save Settings
            </Button>
          </div>
        </form>
      )}

      {health && (
        <div className="rounded-2xl border border-[#E6DFD5] bg-white p-6 space-y-3">
          <h2 className="text-sm font-bold text-[#1F1A17]">System Health</h2>
          <div className="grid sm:grid-cols-2 gap-3 text-sm">
            <div className="flex items-center gap-2 rounded-xl bg-[#E9F5EE]/70 border border-[#B8DEC8] px-4 py-3 text-[#235D3F]">
              <CheckCircle2 className="h-4 w-4" />
              <span>FastAPI: {health.status} (v{health.version})</span>
            </div>
            <div className="flex items-center gap-2 rounded-xl bg-[#E9F5EE]/70 border border-[#B8DEC8] px-4 py-3 text-[#235D3F]">
              <CheckCircle2 className="h-4 w-4" />
              <span>MongoDB: {health.database}</span>
            </div>
          </div>
        </div>
      )}

      <form onSubmit={handleChangePassword} className="rounded-2xl border border-[#E6DFD5] bg-white p-6 space-y-4">
        <div className="flex items-center gap-2">
          <KeyRound className="h-4 w-4 text-[#C84B28]" />
          <h2 className="text-sm font-bold text-[#1F1A17]">Change Admin Password</h2>
        </div>
        <div className="grid sm:grid-cols-3 gap-3 text-sm">
          <div>
            <label htmlFor="cur-pwd" className="block text-xs font-semibold text-[#5A4F47] mb-1">Current Password</label>
            <input
              id="cur-pwd"
              type="password"
              required
              autoComplete="current-password"
              value={currentPassword}
              onChange={(e) => setCurrentPassword(e.target.value)}
              className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2 focus:border-[#C84B28] focus:outline-none"
            />
          </div>
          <div>
            <label htmlFor="new-pwd" className="block text-xs font-semibold text-[#5A4F47] mb-1">New Password</label>
            <input
              id="new-pwd"
              type="password"
              required
              minLength={8}
              autoComplete="new-password"
              value={newPassword}
              onChange={(e) => setNewPassword(e.target.value)}
              className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2 focus:border-[#C84B28] focus:outline-none"
            />
          </div>
          <div>
            <label htmlFor="cfm-pwd" className="block text-xs font-semibold text-[#5A4F47] mb-1">Confirm New</label>
            <input
              id="cfm-pwd"
              type="password"
              required
              minLength={8}
              autoComplete="new-password"
              value={confirmPassword}
              onChange={(e) => setConfirmPassword(e.target.value)}
              className="w-full rounded-xl border border-[#E6DFD5] px-3 py-2 focus:border-[#C84B28] focus:outline-none"
            />
          </div>
        </div>
        <div className="flex justify-end border-t border-[#EFEAE2] pt-3">
          <Button type="submit" loading={changingPwd}>
            <KeyRound className="h-4 w-4" /> Update Password
          </Button>
        </div>
      </form>
    </div>
  );
}
