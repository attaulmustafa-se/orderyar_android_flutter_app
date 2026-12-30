import { Loader2 } from 'lucide-react';

const VARIANTS = {
  primary: 'bg-[#C84B28] text-white hover:bg-[#A93B1D]',
  secondary: 'bg-[#F3ECE1] text-[#1F1A17] hover:bg-[#E7DCCB]',
  outline: 'border border-[#E6DFD5] bg-white text-[#1F1A17] hover:border-[#C84B28]/50 hover:text-[#C84B28]',
  ghost: 'text-[#6E6259] hover:text-[#1F1A17] hover:bg-[#F3ECE1]/70',
  danger: 'bg-red-600 text-white hover:bg-red-700',
};

const SIZES = {
  sm: 'px-3 py-1.5 text-xs rounded-lg gap-1.5',
  md: 'px-4 py-2 text-sm rounded-xl gap-2',
  lg: 'px-5 py-2.5 text-sm rounded-xl gap-2',
};

export default function Button({
  children,
  variant = 'primary',
  size = 'md',
  loading = false,
  disabled = false,
  className = '',
  type = 'button',
  ...props
}) {
  return (
    <button
      type={type}
      disabled={disabled || loading}
      className={`inline-flex items-center justify-center font-semibold transition-colors disabled:opacity-50 disabled:cursor-not-allowed ${VARIANTS[variant] || VARIANTS.primary} ${SIZES[size] || SIZES.md} ${className}`}
      {...props}
    >
      {loading && <Loader2 className="h-3.5 w-3.5 animate-spin" />}
      {children}
    </button>
  );
}
