import { clsx, type ClassValue } from 'clsx'
import { twMerge } from 'tailwind-merge'

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs))
}

export function formatCents(cents: number): string {
  return new Intl.NumberFormat('en-US', {
    style: 'currency',
    currency: 'USD',
    maximumFractionDigits: 0,
  }).format(cents / 100)
}

export function formatDate(dateStr: string): string {
  return new Date(dateStr).toLocaleDateString('en-US', {
    month: 'short',
    day: 'numeric',
    year: 'numeric',
    timeZone: 'UTC', // dates have no time, so local time zones would show the day before in the US
  })
}

export function timeAgo(dateStr: string): string {
  const seconds = Math.floor((Date.now() - new Date(dateStr).getTime()) / 1000)
  if (seconds < 60) return 'just now'
  if (seconds < 3600) return `${Math.floor(seconds / 60)}m ago`
  if (seconds < 86400) return `${Math.floor(seconds / 3600)}h ago`
  return `${Math.floor(seconds / 86400)}d ago`
}

/** Only allow redirects to pages on this site, so a crafted link can't send people elsewhere. */
export function safeNextPath(next: string | null, fallback = '/rent/feed'): string {
  if (!next || !next.startsWith('/')) return fallback
  try {
    const url = new URL(next, 'http://subly.local')
    if (url.origin !== 'http://subly.local') return fallback
    return url.pathname + url.search
  } catch {
    return fallback
  }
}

/** Today as YYYY-MM-DD, to compare with lease dates. */
export function today(): string {
  return new Date().toISOString().slice(0, 10)
}
