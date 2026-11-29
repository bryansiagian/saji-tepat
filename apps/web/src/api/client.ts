// Klien HTTP tipis untuk SajiTepat API. Token disimpan di localStorage; tidak ada secret di frontend.

// VITE_API_BASE_URL:
//   - tidak diset  → http://localhost:8080 (development)
//   - kosong ("")  → domain yang sama dengan web (dipakai container nginx: /api diteruskan ke API)
//   - URL lengkap  → API di alamat itu
const rawBase = import.meta.env.VITE_API_BASE_URL as string | undefined
export const API_BASE = rawBase === undefined ? 'http://localhost:8080' : rawBase.replace(/\/$/, '')

export class ApiError extends Error {
  status: number
  code: string
  fields: Record<string, string>
  constructor(status: number, code: string, message: string, fields: Record<string, string> = {}) {
    super(message)
    this.status = status
    this.code = code
    this.fields = fields
  }
}

const TOKEN_KEY = 'sajitepat.token'
let onUnauthorized: (() => void) | null = null

export const tokenStore = {
  get: () => localStorage.getItem(TOKEN_KEY),
  set: (t: string) => localStorage.setItem(TOKEN_KEY, t),
  clear: () => localStorage.removeItem(TOKEN_KEY),
}

export function setUnauthorizedHandler(fn: () => void) {
  onUnauthorized = fn
}

async function request<T>(method: string, path: string, body?: unknown, raw = false): Promise<T> {
  const headers: Record<string, string> = {}
  const token = tokenStore.get()
  if (token) headers.Authorization = `Bearer ${token}`
  let payload: BodyInit | undefined
  if (body instanceof FormData) {
    payload = body
  } else if (body !== undefined) {
    headers['Content-Type'] = 'application/json'
    payload = JSON.stringify(body)
  }
  let res: Response
  try {
    res = await fetch(API_BASE + path, { method, headers, body: payload })
  } catch {
    throw new ApiError(0, 'NETWORK_ERROR', 'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.')
  }
  if (res.status === 401 && token) {
    onUnauthorized?.()
  }
  if (!res.ok) {
    let data: { code?: string; message?: string; fields?: Record<string, string> } = {}
    try { data = await res.json() } catch { /* bukan JSON */ }
    throw new ApiError(res.status, data.code || 'HTTP_' + res.status, data.message || 'Terjadi kesalahan. Silakan coba lagi.', data.fields || {})
  }
  if (raw) return res as unknown as T
  if (res.status === 204) return undefined as T
  return (await res.json()) as T
}

export const api = {
  get: <T>(p: string) => request<T>('GET', p),
  post: <T>(p: string, b?: unknown) => request<T>('POST', p, b ?? {}),
  put: <T>(p: string, b?: unknown) => request<T>('PUT', p, b),
  patch: <T>(p: string, b?: unknown) => request<T>('PATCH', p, b),
  del: <T>(p: string) => request<T>('DELETE', p),
  upload: <T>(p: string, fd: FormData) => request<T>('POST', p, fd),
  uploadPut: <T>(p: string, fd: FormData) => request<T>('PUT', p, fd),
  /** Unduh file (CSV) dengan header Authorization. */
  async download(p: string, fallbackName: string) {
    const res = await request<Response>('GET', p, undefined, true)
    const blob = await res.blob()
    const cd = res.headers.get('Content-Disposition') || ''
    const name = /filename="([^"]+)"/.exec(cd)?.[1] || fallbackName
    const url = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = url
    a.download = name
    a.click()
    URL.revokeObjectURL(url)
  },
  /** Ambil gambar terproteksi (dengan header Authorization) sebagai Object URL. */
  async fetchImageUrl(p: string): Promise<string> {
    const res = await request<Response>('GET', p, undefined, true)
    return URL.createObjectURL(await res.blob())
  },
}

/** URL lengkap foto: path server "/media/…" digabung alamat API; URL "blob:" dipakai apa adanya. */
export function mediaUrl(path: string | null | undefined): string | null {
  if (!path) return null
  return path.startsWith('blob:') || path.startsWith('http') ? path : API_BASE + path
}

/** FormData berisi satu foto pada field "photo". */
export function photoForm(file: File): FormData {
  const fd = new FormData()
  fd.append('photo', file)
  return fd
}

/** Pesan error ramah untuk ditampilkan. */
export function errMsg(e: unknown): string {
  if (e instanceof ApiError) return e.message
  return 'Terjadi kesalahan tak terduga.'
}
