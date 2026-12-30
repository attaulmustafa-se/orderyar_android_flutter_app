import { useCallback, useEffect, useState } from 'react';
import { MessageSquareHeart, RefreshCw, Sparkles, Star, ThumbsDown, ThumbsUp } from 'lucide-react';
import { fetchFeedbackSummary } from '../api/adminApi.js';
import Button from '../components/common/Button.jsx';
import { CardSkeleton } from '../components/common/Skeleton.jsx';
import { ErrorBanner } from '../components/common/StatusAndErrors.jsx';
import { extractApiError, formatDateTime } from '../utils/formatters.js';

function Stars({ value }) {
  return (
    <span className="inline-flex items-center gap-0.5" aria-label={`${value} out of 5 stars`}>
      {[1, 2, 3, 4, 5].map((n) => (
        <Star
          key={n}
          className={`h-3.5 w-3.5 ${n <= value ? 'fill-[#E89B3C] text-[#E89B3C]' : 'text-[#D6CCC2]'}`}
        />
      ))}
    </span>
  );
}

export default function FeedbackPage() {
  const [tab, setTab] = useState('all'); // 'all' | 'order' | 'ai_chat'
  const [summary, setSummary] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const data = await fetchFeedbackSummary(tab === 'all' ? undefined : tab);
      setSummary(data);
    } catch (err) {
      setError(extractApiError(err));
    } finally {
      setLoading(false);
    }
  }, [tab]);

  useEffect(() => {
    load();
  }, [load]);

  const items = summary?.items || [];

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-bold inline-flex items-center gap-2">
            <MessageSquareHeart className="h-6 w-6 text-[#C84B28]" /> Reviews &amp; AI Feedback
          </h1>
          <p className="text-sm text-[#6E6259]">
            Live customer ratings for delivered orders, individual dishes, and AI assistant chats.
          </p>
        </div>
        <Button variant="outline" size="sm" loading={loading} onClick={load}>
          <RefreshCw className="h-3.5 w-3.5" /> Refresh
        </Button>
      </div>

      {error && <ErrorBanner message={error} onRetry={load} />}

      {loading && !summary ? (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          <CardSkeleton />
          <CardSkeleton />
          <CardSkeleton />
          <CardSkeleton />
        </div>
      ) : summary && (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          <div className="rounded-2xl border border-[#E6DFD5] bg-white p-5">
            <p className="text-xs font-semibold uppercase tracking-[0.06em] text-[#6E6259]">Avg Order Rating</p>
            <p className="text-2xl font-bold mt-1 inline-flex items-center gap-2">
              {summary.avg_order_rating.toFixed(1)}
              <Star className="h-5 w-5 fill-[#E89B3C] text-[#E89B3C]" />
            </p>
            <p className="text-xs text-[#6E6259] mt-0.5">{summary.total_order_reviews} order review(s)</p>
          </div>
          <div className="rounded-2xl border border-[#E6DFD5] bg-white p-5">
            <p className="text-xs font-semibold uppercase tracking-[0.06em] text-[#6E6259]">5-Star Reviews</p>
            <p className="text-2xl font-bold mt-1 text-[#235D3F]">{summary.five_star_count}</p>
            <p className="text-xs text-[#6E6259] mt-0.5">Delighted customers</p>
          </div>
          <div className="rounded-2xl border border-[#E6DFD5] bg-white p-5">
            <p className="text-xs font-semibold uppercase tracking-[0.06em] text-[#6E6259]">AI Helpful Rate</p>
            <p className="text-2xl font-bold mt-1 text-[#C84B28]">{summary.ai_helpful_percent.toFixed(0)}%</p>
            <p className="text-xs text-[#6E6259] mt-0.5">{summary.ai_helpful_count} of {summary.ai_total_feedback} helpful</p>
          </div>
          <div className="rounded-2xl border border-[#E6DFD5] bg-white p-5">
            <p className="text-xs font-semibold uppercase tracking-[0.06em] text-[#6E6259]">Total AI Votes</p>
            <p className="text-2xl font-bold mt-1">{summary.ai_total_feedback}</p>
            <p className="text-xs text-[#6E6259] mt-0.5">Chat quality signals</p>
          </div>
        </div>
      )}

      <div className="flex flex-wrap gap-2">
        {[
          ['all', 'All Feedback'],
          ['order', 'Order & Food Reviews'],
          ['ai_chat', 'AI Assistant Feedback'],
        ].map(([key, label]) => (
          <button
            key={key}
            type="button"
            onClick={() => setTab(key)}
            className={`rounded-full px-4 py-1.5 text-xs font-semibold transition-colors ${
              tab === key ? 'bg-[#1B1714] text-white' : 'bg-[#F3ECE1] text-[#5A4F47] hover:bg-[#E6DFD5]'
            }`}
          >
            {label}
          </button>
        ))}
      </div>

      <div className="rounded-2xl border border-[#E6DFD5] bg-white overflow-hidden divide-y divide-[#EFEAE2]">
        {loading ? (
          <div className="px-5 py-10 text-center text-sm text-[#6E6259]">Loading customer feedback...</div>
        ) : items.length === 0 ? (
          <div className="px-5 py-12 text-center space-y-2">
            <MessageSquareHeart className="h-8 w-8 mx-auto text-[#C7BDB2]" />
            <p className="text-sm font-semibold text-[#1F1A17]">No feedback yet</p>
            <p className="text-xs text-[#6E6259]">Reviews from delivered orders and AI chat ratings will appear here live.</p>
          </div>
        ) : (
          items.map((fb) => (
            <div key={fb.id} className="px-5 py-4 space-y-2">
              <div className="flex flex-wrap items-start justify-between gap-2">
                <div className="space-y-0.5">
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="font-bold text-sm text-[#1F1A17]">{fb.customer_name}</span>
                    {fb.feedback_type === 'order' ? (
                      <span className="rounded-full bg-[#FFF5E5] px-2.5 py-0.5 text-[11px] font-semibold text-[#B36B08]">
                        Order {fb.order_number}
                      </span>
                    ) : (
                      <span className={`inline-flex items-center gap-1 rounded-full px-2.5 py-0.5 text-[11px] font-semibold ${fb.helpful ? 'bg-[#E9F5EE] text-[#235D3F]' : 'bg-red-50 text-red-700'}`}>
                        {fb.helpful ? <ThumbsUp className="h-3 w-3" /> : <ThumbsDown className="h-3 w-3" />}
                        AI Chat · {fb.helpful ? 'Helpful' : 'Needs Work'}
                      </span>
                    )}
                  </div>
                  <p className="text-[11px] text-[#8E8278]">{formatDateTime(fb.created_at)}</p>
                </div>
                <Stars value={fb.rating} />
              </div>

              {fb.comment && (
                <p className="text-sm text-[#1F1A17] bg-[#FAF8F5] border border-[#EFEAE2] rounded-xl px-3.5 py-2.5">
                  “{fb.comment}”
                </p>
              )}

              {fb.message_snippet && (
                <p className="text-xs text-[#6E6259] inline-flex items-center gap-1.5">
                  <Sparkles className="h-3.5 w-3.5 text-[#C84B28] shrink-0" />
                  Reply snippet: <span className="italic truncate max-w-xl">“{fb.message_snippet}”</span>
                </p>
              )}

              {fb.food_ratings?.length > 0 && (
                <div className="flex flex-wrap gap-2 pt-1">
                  {fb.food_ratings.map((fr) => (
                    <span
                      key={fr.menu_item_id}
                      className="inline-flex items-center gap-1.5 rounded-lg border border-[#E6DFD5] bg-white px-2.5 py-1 text-xs"
                    >
                      <span className="font-medium text-[#1F1A17]">{fr.name}</span>
                      <span className="font-bold text-[#E89B3C]">{fr.rating}★</span>
                    </span>
                  ))}
                </div>
              )}
            </div>
          ))
        )}
      </div>
    </div>
  );
}
