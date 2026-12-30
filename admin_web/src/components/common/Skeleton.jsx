/**
 * Lightweight animated skeleton placeholders for Admin Web tables & cards.
 */
export function TableSkeletonRows({ rows = 5, cols = 5 }) {
  return (
    <>
      {Array.from({ length: rows }).map((_, rIdx) => (
        <tr key={rIdx} className="animate-pulse">
          {Array.from({ length: cols }).map((__, cIdx) => (
            <td key={cIdx} className="px-5 py-3.5">
              <div
                className="h-3.5 rounded-md bg-[#EAE3D9]"
                style={{ width: `${cIdx === 0 ? 75 : cIdx === cols - 1 ? 55 : 60}%` }}
              />
            </td>
          ))}
        </tr>
      ))}
    </>
  );
}

export function CardSkeleton({ className = 'h-28' }) {
  return <div className={`rounded-2xl border border-[#E6DFD5] bg-white animate-pulse ${className}`} />;
}
