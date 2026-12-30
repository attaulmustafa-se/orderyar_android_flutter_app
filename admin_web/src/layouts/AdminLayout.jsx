import { useState } from 'react';
import { Link, NavLink, Outlet, useNavigate } from 'react-router-dom';
import {
  BarChart3,
  Boxes,
  ClipboardList,
  CreditCard,
  History,
  LayoutDashboard,
  LogOut,
  Menu,
  QrCode,
  Settings,
  ShieldAlert,
  TicketPercent,
  UtensilsCrossed,
  X,
} from 'lucide-react';
import { useAuth } from '../context/AuthContext.jsx';
import { useToast } from '../context/ToastContext.jsx';

const NAV_GROUPS = [
  {
    label: 'Operations',
    items: [
      { to: '/', label: 'Overview', icon: LayoutDashboard, end: true },
      { to: '/orders', label: 'Orders', icon: ClipboardList },
      { to: '/cancellations', label: 'Cancellation Requests', icon: ShieldAlert },
      { to: '/activity', label: 'Activity Log', icon: History },
    ],
  },
  {
    label: 'Catalog & Growth',
    items: [
      { to: '/menu', label: 'Menu & AR Items', icon: UtensilsCrossed },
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

export default function AdminLayout() {
  const [drawerOpen, setDrawerOpen] = useState(false);
  const { user, logout } = useAuth();
  const toast = useToast();
  const navigate = useNavigate();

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
              {group.items.map(({ to, label, icon: Icon, end }) => (
                <NavLink
                  key={to}
                  to={to}
                  end={end}
                  onClick={() => setDrawerOpen(false)}
                  className={({ isActive }) =>
                    `flex items-center gap-3 rounded-xl px-3.5 py-2 text-sm font-medium transition-colors ${
                      isActive
                        ? 'bg-[#C84B28] text-white'
                        : 'text-[#CFC6BC] hover:bg-white/10 hover:text-white'
                    }`
                  }
                >
                  <Icon className="h-4 w-4 shrink-0" />
                  <span>{label}</span>
                </NavLink>
              ))}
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
        <header className="sticky top-0 z-30 h-16 border-b border-[#E6DFD5] bg-white px-4 sm:px-6 flex items-center justify-between">
          <div className="flex items-center gap-3">
            <button type="button" onClick={() => setDrawerOpen(true)} className="lg:hidden rounded-lg border border-[#E6DFD5] p-2">
              <Menu className="h-4 w-4" />
            </button>
            <span className="text-sm font-medium text-[#6E6259]">Orderyar Bistro — Islamabad</span>
          </div>
          <div className="flex items-center gap-2.5">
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
