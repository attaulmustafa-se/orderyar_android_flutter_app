import { AlertTriangle, RotateCcw } from 'lucide-react';
import Button from './Button.jsx';

const STATUS_STYLES = {
  Pending: 'bg-[#FFF5E5] text-[#B36B08] border-[#F0D3A0]',
  Preparing: 'bg-[#FCECE7] text-[#B53D1E] border-[#F3C5B6]',
  Ready: 'bg-[#E9F5EE] text-[#235D3F] border-[#B8DEC8]',
  Completed: 'bg-[#1B1714] text-white border-[#1B1714]',
  Cancelled: 'bg-red-50 text-red-700 border-red-200',
};

export function OrderStatusBadge({ status }) {
  return (
    <span className={`inline-flex items-center gap-1.5 rounded-full border px-2.5 py-0.5 text-xs font-semibold ${STATUS_STYLES[status] || 'bg-slate-100 text-slate-700 border-slate-200'}`}>
      <span className="h-1.5 w-1.5 rounded-full bg-current" />
      {status}
    </span>
  );
}

export function ErrorBanner({ message, onRetry }) {
  return (
    <div role="alert" className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-800">
      <span className="inline-flex items-center gap-2">
        <AlertTriangle className="h-4 w-4 shrink-0" />
        {message}
      </span>
      {onRetry && (
        <Button variant="outline" size="sm" onClick={onRetry}>
          <RotateCcw className="h-3.5 w-3.5" /> Retry
        </Button>
      )}
    </div>
  );
}
