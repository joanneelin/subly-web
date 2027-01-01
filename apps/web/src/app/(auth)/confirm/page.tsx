'use client'

import { useEffect, useState } from 'react'
import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { createClient } from '@/lib/supabase/client'

/** Where the sign-up email's link lands. Signs the person in and starts setup. */
export default function ConfirmPage() {
  const router = useRouter()
  const [supabase] = useState(createClient)
  const [status, setStatus] = useState<'checking' | 'confirmed' | 'expired'>('checking')

  useEffect(() => {
    const failed = /[?&#]error=/.test(window.location.search + window.location.hash)
    supabase.auth.getSession().then(({ data }) => {
      if (data.session) {
        router.replace('/rent/onboarding')
        router.refresh()
      } else {
        // Without a session the link was opened in another browser, which still confirms the email
        setStatus(failed ? 'expired' : 'confirmed')
      }
    })
  }, [supabase, router])

  return (
    <div className="min-h-screen flex items-center justify-center bg-gray-50 p-4">
      <div className="bg-white rounded-2xl shadow-sm border p-8 w-full max-w-md text-center">
        {status === 'checking' && <p className="text-sm text-gray-500">Confirming your email...</p>}
        {status === 'confirmed' && (
          <>
            <h1 className="text-2xl font-bold text-gray-900 mb-2">Your email is confirmed</h1>
            <p className="text-sm text-gray-600 mb-6">Sign in to finish setting up your account.</p>
          </>
        )}
        {status === 'expired' && (
          <>
            <h1 className="text-2xl font-bold text-gray-900 mb-2">This link didn&apos;t work</h1>
            <p className="text-sm text-gray-600 mb-6">
              It may have expired or already been used. Try signing in, or sign up again to get a new link.
            </p>
          </>
        )}
        {status !== 'checking' && (
          <div className="flex justify-center gap-6 text-sm font-medium">
            <Link href="/sign-in?next=/rent/onboarding" className="text-brand-600 hover:underline">Sign in</Link>
            {status === 'expired' && <Link href="/sign-up" className="text-brand-600 hover:underline">Sign up</Link>}
          </div>
        )}
      </div>
    </div>
  )
}
