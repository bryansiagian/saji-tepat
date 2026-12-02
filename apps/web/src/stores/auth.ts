import { defineStore } from 'pinia'
import { api, tokenStore } from '../api/client'
import type { AuthResponse, Category, Menu, Store, User } from '../api/types'
import { todayJakarta } from '../lib/format'

export const useAuth = defineStore('auth', {
  state: () => ({
    user: null as User | null,
    store: null as Store | null,
    menus: [] as Menu[],
    categories: [] as Category[],
    loaded: false,
  }),
  getters: {
    isLoggedIn: (s) => !!s.user,
    activeMenus: (s) => s.menus.filter((m) => m.active),
    today: (s) => todayJakarta(s.store?.timezone || 'Asia/Jakarta'),
    isSimulation: (s) => !!s.store?.name.toLowerCase().includes('simulasi'),
  },
  actions: {
    async bootstrap() {
      if (this.loaded) return
      this.loaded = true
      if (!tokenStore.get()) return
      try {
        const me = await api.get<{ user: User; store: Store }>('/api/v1/me')
        this.user = me.user
        this.store = me.store
        await this.loadMenus()
      } catch {
        this.reset()
      }
    },
    applyAuth(r: AuthResponse) {
      tokenStore.set(r.token)
      this.user = r.user
      this.store = r.store
      this.loaded = true
    },
    async login(email: string, password: string) {
      this.applyAuth(await api.post<AuthResponse>('/api/v1/auth/login', { email, password }))
      await this.loadMenus()
    },
    async register(payload: { name: string; email: string; password: string; store_name: string; otp: string }) {
      this.applyAuth(await api.post<AuthResponse>('/api/v1/auth/register', { ...payload, timezone: 'Asia/Jakarta' }))
      this.menus = []
      this.categories = []
    },
    /** Lupa kata sandi: ganti sandi memakai kode OTP dari email, lalu langsung masuk. */
    /** Ganti kata sandi lewat OTP. Tidak langsung masuk: pengguna diarahkan ke halaman Masuk. */
    async resetPassword(payload: { email: string; otp: string; new_password: string }) {
      await api.post('/api/v1/auth/password/reset', payload)
    },
    async loginWithGoogle(idToken: string, storeName?: string) {
      const res = await api.post<AuthResponse>('/api/v1/auth/google', {
        id_token: idToken,
        store_name: storeName || '',
        timezone: 'Asia/Jakarta',
      })
      this.applyAuth(res)
      await this.loadMenus()
      return res
    },
    async linkGoogle(idToken: string) {
      this.user = await api.post<User>('/api/v1/auth/google/link', { id_token: idToken })
    },
    async loadMenus() {
      const [r, c] = await Promise.all([
        api.get<{ menus: Menu[] }>('/api/v1/menus'),
        api.get<{ categories: Category[] }>('/api/v1/menu-categories'),
      ])
      this.menus = r.menus
      this.categories = c.categories
    },
    async updateMe(patch: Partial<Pick<User, 'name'>>) {
      this.user = await api.patch<User>('/api/v1/me', patch)
    },
    async updateStore(patch: Partial<Pick<Store, 'name' | 'timezone' | 'buffer_percent' | 'onboarding_done' | 'show_revenue'>>) {
      this.store = await api.patch<Store>('/api/v1/store', patch)
    },
    async logout() {
      try { await api.post('/api/v1/auth/logout') } catch { /* sesi mungkin sudah berakhir */ }
      this.reset()
    },
    reset() {
      tokenStore.clear()
      this.user = null
      this.store = null
      this.menus = []
      this.categories = []
    },
  },
})
