import { useEffect, useRef, useState } from 'react';
import { Link, NavLink, Outlet, useNavigate } from 'react-router-dom';
import {
  BarChart3,
  Bell,
  BellOff,
  BellRing,
  Boxes,
  ClipboardList,
  CreditCard,
  Film,
  History,
  Image,
  LayoutDashboard,
  LogOut,
  Menu,
  MessageSquareHeart,
  Moon,
  Percent,
  QrCode,
  Rows3,
  Settings,
  ShieldAlert,
  Sun,
  TicketPercent,
  UtensilsCrossed,
  X,
} from 'lucide-react';
import { fetchAllOrders, fetchCancellationRequests } from '../api/adminApi.js';
import { useAuth } from '../context/AuthContext.jsx';
import { useToast } from '../context/ToastContext.jsx';

const NAV_GROUPS = [
  {
    label: 'Operations',
    items: [
      { to: '/', label: 'Overview', icon: LayoutDashboard, end: true },
      { to: '/orders', label: 'Orders', icon: ClipboardList, badgeKey: 'orders' },
      { to: '/cancellations', label: 'Cancellation Requests', icon: ShieldAlert, badgeKey: 'cancellations' },
      { to: '/feedback', label: 'Reviews & AI Feedback', icon: MessageSquareHeart },
      { to: '/activity', label: 'Activity Log', icon: History },
    ],
  },
  {
    label: 'Catalog & Growth',
    items: [
      { to: '/menu', label: 'Menu & AR Items', icon: UtensilsCrossed },
      { to: '/banners', label: 'Hero Banners', icon: Image },
      { to: '/video', label: 'Home Video', icon: Film },
      { to: '/deals', label: 'Exclusive Deals', icon: Percent },
      { to: '/notifications', label: 'Push / Marketing', icon: BellRing },
      { to: '/inventory', label: 'Inventory', icon: Boxes },
      { to: '/vouchers', label: 'Vouchers', icon: TicketPercent },
      { to: '/qr', label: 'QR Management', icon: QrCode },
    ],
  },
  {
    label: 'Business',
    items: [
      { to: '/reports', label: 'Sales Reports', icon: BarChart3 },
      { to: '/subscription', label: 'Subscription', icon: CreditCard },
      { to: '/settings', label: 'Settings', icon: Settings },
    ],
  },
];

function playKitchenChime() {
  try {
    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    if (!AudioCtx) return;
    const ctx = new AudioCtx();
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(880, ctx.currentTime);
    osc.frequency.exponentialRampToValueAtTime(1174.66, ctx.currentTime + 0.14);
    gain.gain.setValueAtTime(0.08, ctx.currentTime);
    gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.45);
    osc.connect(gain);
    gain.connect(ctx.destination);
    osc.start();
    osc.stop(ctx.currentTime + 0.46);
  } catch {
    // Browser autoplay policies may block audio until user interacts
  }
}

export default function AdminLayout() {
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [darkMode, setDarkMode] = useState(() => localStorage.getItem('oy_admin_dark') === '1');
  const [compact, setCompact] = useState(() => localStorage.getItem('oy_admin_compact') === '1');
  const [soundOn, setSoundOn] = useState(() => localStorage.getItem('oy_admin_sound') !== '0');
  const [badges, setBadges] = useState({ orders: 0, cancellations: 0 });
  const prevOrdersRef = useRef(null);

  const { user, logout } = useAuth();
  const toast = useToast();
  const navigate = useNavigate();

  useEffect(() => {
    document.documentElement.classList.toggle('dark', darkMode);
    localStorage.setItem('oy_admin_dark', darkMode ? '1' : '0');
  }, [darkMode]);

  useEffect(() => {
    document.documentElement.classList.toggle('compact', compact);
    localStorage.setItem('oy_admin_compact', compact ? '1' : '0');
  }, [compact]);

  useEffect(() => {
    localStorage.setItem('oy_admin_sound', soundOn ? '1' : '0');
  }, [soundOn]);

  // Live polling for pending order & cancellation badges + subtle new-order alert
  useEffect(() => {
    let active = true;
    const poll = async () => {
      try {
        const [pendingOrders, pendingCancels] = await Promise.all([
          fetchAllOrders({ status: 'Pending', limit: 100 }),
          fetchCancellationRequests('Pending Approval').catch(() => []),
        ]);
        if (!active) return;
        const nextOrders = Array.isArray(pendingOrders) ? pendingOrders.length : 0;
        const nextCancels = Array.isArray(pendingCancels) ? pendingCancels.length : 0;
        if (prevOrdersRef.current !== null && nextOrders > prevOrdersRef.current) {
          toast.info(`New incoming order received (${nextOrders} pending).`);
          if (soundOn) playKitchenChime();
        }
        prevOrdersRef.current = nextOrders;
        setBadges({ orders: nextOrders, cancellations: nextCancels });
      } catch {
        // Ignore transient poll errors silently
      }
    };
    poll();
    const id = window.setInterval(poll, 20000);
    return () => {
      active = false;
      window.clearInterval(id);
    };
  }, [soundOn, toast]);

  const handleLogout = () => {
    logout();
    toast.info('Signed out.');
    navigate('/login');
  };

  const sidebar = (
    <div className="flex h-full flex-col bg-[#1B1714] text-white">
      <div className="flex h-16 items-center justify-between px-5 border-b border-white/10">
        <Link to="/" className="flex items-center gap-2.5" onClick={() => setDrawerOpen(false)}>
          <span className="flex h-8 w-8 items-center justify-center rounded-lg bg-[#C84B28]">
            <UtensilsCrossed className="h-4 w-4" />
          </span>
          <div className="leading-none">
            <span className="font-bold text-base block">Orderyar</span>
            <span className="text-[10px] uppercase tracking-[0.14em] text-[#F4A261]">
              Admin Web
            </span>
          </div>
        </Link>
        <button type="button" onClick={() => setDrawerOpen(false)} className="lg:hidden text-[#CFC6BC]">
          <X className="h-5 w-5" />
        </button>
      </div>
      <nav className="flex-1 overflow-y-auto px-3 py-4 space-y-5">
        {NAV_GROUPS.map((group) => (
          <div key={group.label}>
            <p className="px-3.5 mb-1.5 text-[10px] font-bold uppercase tracking-[0.14em] text-[#8E8278]">
              {group.label}
            </p>
            <div className="space-y-0.5">
              {group.items.map(({ to, label, icon: Icon, end, badgeKey }) => {
                const count = badgeKey ? badges[badgeKey] || 0 : 0;
                return (
                  <NavLink
                    key={to}
                    to={to}
                    end={end}
                    onClick={() => setDrawerOpen(false)}
                    className={({ isActive }) =>
                      `flex items-center justify-between gap-2 rounded-xl px-3.5 py-2 text-sm font-medium transition-colors ${
                        isActive
                          ? 'bg-[#C84B28] text-white'
                          : 'text-[#CFC6BC] hover:bg-white/10 hover:text-white'
                      }`
                    }
                  >
                    <span className="flex items-center gap-3 min-w-0">
                      <Icon className="h-4 w-4 shrink-0" />
                      <span className="truncate">{label}</span>
                    </span>
                    {count > 0 && (
                      <span className="shrink-0 rounded-full bg-[#F4A261] px-1.5 py-0.5 text-[10px] font-bold text-[#1B1714] leading-none">
                        {count}
                      </span>
                    )}
                  </NavLink>
                );
              })}
            </div>
          </div>
        ))}
      </nav>
      <div className="border-t border-white/10 p-3">
        <button
          type="button"
          onClick={handleLogout}
          className="flex w-full items-center gap-2.5 rounded-xl px-3.5 py-2 text-xs font-medium text-red-300 hover:bg-red-500/15"
        >
          <LogOut className="h-3.5 w-3.5" /> Sign Out
        </button>
      </div>
    </div>
  );

  return (
    <div className="min-h-screen flex bg-[#F6F5F3]">
      <aside className="hidden lg:block w-64 shrink-0 sticky top-0 h-screen">{sidebar}</aside>
      {drawerOpen && (
        <div className="fixed inset-0 z-50 lg:hidden flex">
          <div className="absolute inset-0 bg-black/50" onClick={() => setDrawerOpen(false)} />
          <aside className="relative z-10 w-64 h-full">{sidebar}</aside>
        </div>
      )}
      <div className="flex-1 flex flex-col min-w-0">
        <header className="sticky top-0 z-30 h-16 border-b border-[#E6DFD5] bg-white px-4 sm:px-6 flex items-center justify-between gap-3">
          <div className="flex items-center gap-3">
            <button type="button" onClick={() => setDrawerOpen(true)} className="lg:hidden rounded-lg border border-[#E6DFD5] p-2">
              <Menu className="h-4 w-4" />
            </button>
            <span className="text-sm font-medium text-[#6E6259]">Orderyar Bistro — Islamabad</span>
          </div>
          <div className="flex items-center gap-1.5 sm:gap-2">
            <button
              type="button"
              title={soundOn ? 'Mute incoming order chime' : 'Enable incoming order chime'}
              onClick={() => setSoundOn((v) => !v)}
              className={`rounded-lg border p-2 text-xs transition-colors ${
                soundOn ? 'border-[#E6DFD5] text-[#C84B28]' : 'border-[#E6DFD5] text-[#8E8278]'
              }`}
            >
              {soundOn ? <Bell className="h-4 w-4" /> : <BellOff className="h-4 w-4" />}
            </button>
            <button
              type="button"
              title={compact ? 'Switch to comfortable table density' : 'Switch to compact kitchen tables'}
              onClick={() => setCompact((v) => !v)}
              className={`rounded-lg border p-2 text-xs transition-colors ${
                compact ? 'border-[#C84B28] bg-[#FCECE7] text-[#C84B28]' : 'border-[#E6DFD5] text-[#6E6259]'
              }`}
            >
              <Rows3 className="h-4 w-4" />
            </button>
            <button
              type="button"
              title={darkMode ? 'Switch to light mode' : 'Switch to dark mode'}
              onClick={() => setDarkMode((v) => !v)}
              className="rounded-lg border border-[#E6DFD5] p-2 text-[#6E6259] hover:text-[#1F1A17]"
            >
              {darkMode ? <Sun className="h-4 w-4" /> : <Moon className="h-4 w-4" />}
            </button>
            <div className="h-6 w-px bg-[#E6DFD5] mx-1 hidden sm:block" />
            <div className="text-right hidden sm:block leading-tight">
              <p className="text-xs font-semibold">{user?.name}</p>
              <p className="text-[11px] text-[#6E6259] capitalize">{user?.role}</p>
            </div>
            <div className="flex h-8 w-8 items-center justify-center rounded-full bg-[#1B1714] text-xs font-bold text-[#F4A261]">
              {user?.name?.charAt(0)?.toUpperCase() || 'A'}
            </div>
          </div>
        </header>
        <main className="flex-1 p-4 sm:p-6 lg:p-8 max-w-[1400px] w-full mx-auto">
          <Outlet />
        </main>
      </div>
    </div>
  );
}
