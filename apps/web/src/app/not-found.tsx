import Link from 'next/link'

export default function NotFound() {
  return (
    <div className="min-h-screen flex flex-col items-center justify-center bg-gray-50 p-6 text-center">
      <Link href="/">
        <img src="/logo.png" alt="Subly" className="h-24 w-auto mb-8" />
      </Link>
      <h1 className="text-2xl font-bold text-gray-900 mb-2">We can&apos;t find that page</h1>
      <p className="text-sm text-gray-600 mb-8 max-w-sm">
        The address may be mistyped, or the listing may have been taken down.
      </p>
      <div className="flex items-center gap-6">
        <Link
          href="/rent/feed"
          className="px-6 py-2.5 text-sm font-medium bg-brand-600 text-white rounded-xl hover:bg-brand-700 transition"
        >
          Browse listings
        </Link>
        <Link href="/" className="text-sm font-medium text-brand-600 hover:underline">Go home</Link>
      </div>
    </div>
  )
}
