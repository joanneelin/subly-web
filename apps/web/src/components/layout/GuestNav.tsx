import Link from 'next/link'

const signInClass = 'text-center text-sm font-medium text-gray-700 border border-gray-300 rounded-lg hover:bg-gray-50 transition-colors'
const signUpClass = 'text-center text-sm font-medium text-white bg-brand-600 rounded-lg hover:bg-brand-700 transition-colors'

/** Navigation for people browsing listings without an account. */
export function GuestNav() {
  return (
    <>
      {/* Desktop sidebar */}
      <nav className="hidden md:flex flex-col fixed left-0 top-0 h-full w-60 bg-white border-r border-gray-200 p-4 z-40">
        <Link href="/" className="mb-8 px-2">
          <img src="/logo.png" alt="Subly" className="h-16 w-auto" />
        </Link>

        <div className="flex-1">
          <Link href="/rent/feed" className="flex items-center gap-3 px-3 py-2.5 rounded-xl text-sm font-medium bg-brand-50 text-brand-700">
            <svg className="w-5 h-5" fill="none" viewBox="0 0 24 24" stroke="currentColor">
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0z" />
            </svg>
            Browse
          </Link>
        </div>

        <p className="px-1 mb-3 text-sm text-gray-500">Want to rent or list a place?</p>
        <div className="flex flex-col gap-2">
          <Link href="/sign-up" className={`${signUpClass} py-2.5`}>Sign up</Link>
          <Link href="/sign-in" className={`${signInClass} py-2.5`}>Sign in</Link>
        </div>
      </nav>

      {/* Mobile bottom bar */}
      <nav className="md:hidden fixed bottom-0 left-0 right-0 bg-white border-t border-gray-200 z-40 flex items-center gap-2 px-4 py-3">
        <Link href="/" className="mr-auto">
          <img src="/logo.png" alt="Subly" className="h-9 w-auto" />
        </Link>
        <Link href="/sign-in" className={`${signInClass} px-4 py-2`}>Sign in</Link>
        <Link href="/sign-up" className={`${signUpClass} px-4 py-2`}>Sign up</Link>
      </nav>
    </>
  )
}
