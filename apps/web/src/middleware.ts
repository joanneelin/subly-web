import { NextResponse, type NextRequest } from 'next/server'
import { createMiddlewareClient } from '@/lib/supabase/middleware'

const AUTH_PATHS = ['/sign-in', '/sign-up', '/forgot-password', '/verify-email']

// Everything that needs an account lives under these. Any other address is public, so a
// mistyped one shows the "page not found" page instead of asking people to sign in.
const APP_PATHS = ['/rent', '/list']

// Anyone can browse listings. Messaging, saving and hosting still need an account.
const GUEST_PATHS = ['/rent/feed', '/rent/profile']

export async function middleware(request: NextRequest) {
  const { supabase, response } = createMiddlewareClient(request)
  const { data: { user } } = await supabase.auth.getUser()

  const { pathname, search } = request.nextUrl
  const isAuthPath = AUTH_PATHS.some((p) => pathname.startsWith(p))
  const isGuestPath = GUEST_PATHS.some((p) => pathname === p || pathname.startsWith(`${p}/`))
  const isAppPath = APP_PATHS.some((p) => pathname === p || pathname.startsWith(`${p}/`))

  // Unauthenticated user trying to access protected route
  if (!user && isAppPath && !isGuestPath) {
    const next = encodeURIComponent(pathname + search)
    return NextResponse.redirect(new URL(`/sign-in?next=${next}`, request.url))
  }

  // Authenticated user on sign-in/sign-up → back to landing
  if (user && isAuthPath) {
    return NextResponse.redirect(new URL('/', request.url))
  }

  return response
}

export const config = {
  matcher: ['/((?!_next/static|_next/image|favicon.ico|.*\\.(?:svg|png|jpg|jpeg|gif|webp)$).*)'],
}
