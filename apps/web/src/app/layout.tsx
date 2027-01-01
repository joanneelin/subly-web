import type { Metadata } from 'next'
import './globals.css'

const title = 'Subly: campus subletting made simple'
const description = 'Find and list sublets with other students at your university.'

export const metadata: Metadata = {
  metadataBase: new URL('https://subly-web-web.vercel.app'),
  title,
  description,
  openGraph: { title, description, siteName: 'Subly', type: 'website' },
  twitter: { card: 'summary_large_image', title, description },
}

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  )
}
