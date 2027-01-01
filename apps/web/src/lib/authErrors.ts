import type { AuthError } from '@supabase/supabase-js'

const MESSAGES: Record<string, string> = {
  user_already_exists: 'That email already has an account. Try signing in instead.',
  email_exists: 'That email already has an account. Try signing in instead.',
  invalid_credentials: 'Invalid email or password.',
  email_not_confirmed: 'Confirm your email first. Check your inbox for the link we sent you.',
  email_address_invalid: "That email address doesn't look right.",
  validation_failed: "That email address doesn't look right.",
  weak_password: 'Choose a stronger password, such as a longer one.',
  same_password: 'Choose a password you haven’t used here before.',
  over_email_send_rate_limit: "We've sent too many emails. Please try again in an hour.",
  over_request_rate_limit: 'Too many tries. Please wait a few minutes and try again.',
  signup_disabled: 'Sign-ups are closed right now.',
}

/** Turns a Supabase sign-in error into something a person can act on. */
export function authErrorMessage(error: AuthError): string {
  // Supabase uses one code for both its hourly limit and its short wait between emails
  if (error.code === 'over_email_send_rate_limit' && /after \d+ seconds?/.test(error.message)) {
    return 'We just sent you an email. Please wait a minute before asking for another.'
  }
  return MESSAGES[error.code ?? ''] ?? 'Something went wrong. Check your connection and try again.'
}
