'use client'

import { useEffect, useState } from 'react'
import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { createClient } from '@/lib/supabase/client'
import { authErrorMessage } from '@/lib/authErrors'
import { Input } from '@/components/ui/Input'
import { Button } from '@/components/ui/Button'

export default function ResetPasswordPage() {
  const router = useRouter()
  const [supabase] = useState(createClient)
  const [status, setStatus] = useState<'checking' | 'ready' | 'invalid'>('checking')
  const [password, setPassword] = useState('')
  const [confirm, setConfirm] = useState('')
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)

  // The emailed link carries a one-time token. It's only used when the form is sent, because
  // school email filters open links to scan them and would use it up first.
  const [token, setToken] = useState<string | null>(null)

  useEffect(() => {
    const emailed = new URLSearchParams(window.location.search).get('token_hash')
    if (emailed) {
      setToken(emailed)
      setStatus('ready')
      return
    }
    // Older links sign the person in before getSession resolves
    supabase.auth.getSession().then(({ data }) => setStatus(data.session ? 'ready' : 'invalid'))
  }, [supabase])

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault()
    setError(null)
    if (password.length < 8) { setError('Password must be at least 8 characters.'); return }
    if (password !== confirm) { setError('Passwords do not match.'); return }

    setLoading(true)
    if (token) {
      const { error: tokenError } = await supabase.auth.verifyOtp({ token_hash: token, type: 'recovery' })
      if (tokenError) {
        setLoading(false)
        if (tokenError.code === 'otp_expired') setStatus('invalid')
        else setError(authErrorMessage(tokenError))
        return
      }
      setToken(null) // Used up, and now signed in, so another try skips this step
    }
    const { error: updateError } = await supabase.auth.updateUser({ password })
    setLoading(false)
    if (updateError) { setError(authErrorMessage(updateError)); return }

    router.push('/rent/feed')
    router.refresh()
  }

  return (
    <div className="min-h-screen flex items-center justify-center bg-gray-50 p-4">
      <div className="bg-white rounded-2xl shadow-sm border p-8 w-full max-w-md">
        <h1 className="text-2xl font-bold text-gray-900 text-center mb-6">Choose a new password</h1>

        {status === 'checking' && <p className="text-center text-sm text-gray-500">Checking your link...</p>}

        {status === 'invalid' && (
          <div className="text-center">
            <p className="text-sm text-gray-600 mb-6">
              This link has expired or was already used. If you asked for more than one, use the newest email.
            </p>
            <Link href="/forgot-password" className="text-brand-600 hover:underline text-sm font-medium">
              Get a new link
            </Link>
          </div>
        )}

        {status === 'ready' && (
          <form onSubmit={handleSubmit} className="space-y-4">
            <Input
              id="password"
              label="New password"
              type="password"
              placeholder="Min. 8 characters"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              required
              autoComplete="new-password"
            />
            <Input
              id="confirm"
              label="Confirm new password"
              type="password"
              placeholder="Repeat your password"
              value={confirm}
              onChange={(e) => setConfirm(e.target.value)}
              required
              autoComplete="new-password"
            />
            {error && (
              <div className="rounded-lg bg-red-50 border border-red-200 p-3 text-sm text-red-700">{error}</div>
            )}
            <Button type="submit" size="lg" loading={loading} className="w-full">
              Save password
            </Button>
          </form>
        )}
      </div>
    </div>
  )
}
