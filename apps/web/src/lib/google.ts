export const GOOGLE_CLIENT_ID =
  (import.meta.env.VITE_GOOGLE_CLIENT_ID as string | undefined)?.trim() ||
  '342456706355-c5g9f50m4tl7mqune4mk8etpnsskf47l.apps.googleusercontent.com'

interface GoogleAccountsID {
  initialize: (cfg: {
    client_id: string
    callback: (res: { credential?: string }) => void
  }) => void
  renderButton: (
    parent: HTMLElement,
    options: {
      theme?: 'outline' | 'filled_blue' | 'filled_black'
      size?: 'large' | 'medium' | 'small'
      text?: 'signin_with' | 'signup_with' | 'continue_with' | 'signin'
      shape?: 'rectangular' | 'pill'
      width?: number
      locale?: string
    },
  ) => void
}

declare global {
  interface Window {
    google?: { accounts?: { id?: GoogleAccountsID } }
  }
}

let scriptPromise: Promise<GoogleAccountsID> | null = null

export function loadGoogleIdentity(): Promise<GoogleAccountsID> {
  if (window.google?.accounts?.id) return Promise.resolve(window.google.accounts.id)
  if (scriptPromise) return scriptPromise

  scriptPromise = new Promise((resolve, reject) => {
    const existing = document.querySelector<HTMLScriptElement>('script[data-gsi="1"]')
    const finish = () => {
      const api = window.google?.accounts?.id
      if (api) resolve(api)
      else {
        scriptPromise = null
        reject(new Error('Layanan masuk Google tidak tersedia saat ini.'))
      }
    }
    if (existing) {
      existing.addEventListener('load', finish, { once: true })
      existing.addEventListener('error', () => {
        scriptPromise = null
        reject(new Error('Gagal memuat skrip Google. Periksa koneksi internet Anda.'))
      }, { once: true })
      return
    }
    const s = document.createElement('script')
    s.src = 'https://accounts.google.com/gsi/client'
    s.async = true
    s.defer = true
    s.dataset.gsi = '1'
    s.onload = finish
    s.onerror = () => {
      scriptPromise = null
      reject(new Error('Gagal memuat skrip Google. Periksa koneksi internet Anda.'))
    }
    document.head.appendChild(s)
  })
  return scriptPromise
}
