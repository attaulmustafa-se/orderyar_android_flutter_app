import { Loader2, ShieldAlert } from 'lucide-react';
import { Navigate, useLocation } from 'react-router-dom';
import { useAuth } from '../context/AuthContext.jsx';
import Button from './common/Button.jsx';

export default function AdminGuard({ children }) {
  const { isAuthenticated, isAdmin, loading, user, logout } = useAuth();
  const location = useLocation();

  if (loading) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[#F6F5F3] text-sm text-[#6E6259] gap-2">
        <Loader2 className="h-4 w-4 animate-spin text-[#C84B28]" />
        Verifying administrator session...
      </div>
    );
  }

  if (!isAuthenticated) {
    const redirect = encodeURIComponent(location.pathname + location.search);
    return <Navigate to={`/login?redirect=${redirect}`} replace />;
  }

  if (!isAdmin) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[#F6F5F3] p-6">
        <div className="max-w-md w-full rounded-2xl border border-[#E6DFD5] bg-white p-8 text-center space-y-4">
          <div className="mx-auto flex h-12 w-12 items-center justify-center rounded-xl bg-red-50 text-red-600">
            <ShieldAlert className="h-6 w-6" />
          </div>
          <h1 className="text-xl font-bold">Administrator Access Required</h1>
          <p className="text-sm text-[#6E6259]">
            Signed in as <strong>{user?.email}</strong> ({user?.role}). Only restaurant
            administrators can access Orderyar Admin Web.
          </p>
          <Button onClick={logout}>Sign Out</Button>
        </div>
      </div>
    );
  }

  return children;
}
