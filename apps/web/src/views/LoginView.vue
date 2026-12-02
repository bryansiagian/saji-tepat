<script setup lang="ts">
import { ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ArrowRight, Mail, Lock, AlertCircle, Loader2 } from 'lucide-vue-next'
import AuthLayout from '../components/AuthLayout.vue'
import PasswordInput from '../components/PasswordInput.vue'
import GoogleSignInButton from '../components/GoogleSignInButton.vue'
import { useAuth } from '../stores/auth'
import { ApiError, errMsg } from '../api/client'

const auth = useAuth()
const router = useRouter()
const route = useRoute()
const email = ref(typeof route.query.email === 'string' ? route.query.email : '')
/** Datang dari halaman atur ulang kata sandi yang berhasil. */
const resetDone = route.query.reset === '1'
const password = ref('')
const error = ref('')
const loading = ref(false)

async function submit() {
  error.value = ''
  if (!email.value.trim() || !password.value) {
    error.value = 'Isi email dan kata sandi terlebih dahulu.'
    return
  }
  loading.value = true
  try {
    await auth.login(email.value.trim(), password.value)
    const next = typeof route.query.next === 'string' && route.query.next.startsWith('/') ? route.query.next : '/dashboard'
    router.push(next)
  } catch (e) {
    error.value = e instanceof ApiError && e.status === 401 ? 'Email atau kata sandi salah.' : errMsg(e)
  } finally {
    loading.value = false
  }
}

async function onGoogle(idToken: string) {
  error.value = ''
  loading.value = true
  try {
    const res = await auth.loginWithGoogle(idToken)
    if (res.store && !res.store.onboarding_done) {
      router.push({ name: 'onboarding' })
      return
    }
    const next = typeof route.query.next === 'string' && route.query.next.startsWith('/') ? route.query.next : '/dashboard'
    router.push(next)
  } catch (e) {
    error.value = errMsg(e)
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <AuthLayout>
    <span class="eyebrow">Selamat datang kembali</span>
    <h1>Masuk ke tokomu</h1>
    <p class="sub">Lanjutkan merencanakan porsi hari ini.</p>

    <div v-if="resetDone" class="alert ok" role="status">Kata sandi berhasil diubah. Silakan masuk dengan kata sandi baru.</div>

    <form class="form" novalidate @submit.prevent="submit">
      <div class="field">
        <label for="email">Email</label>
        <div class="with-icon">
          <Mail :size="18" class="lead" aria-hidden="true" />
          <input
            id="email" v-model="email" class="input" :class="{ invalid: !!error }" type="email" inputmode="email" autocomplete="username"
            placeholder="nama@usaha.id" autofocus :aria-invalid="!!error" aria-describedby="login-error"
          />
        </div>
      </div>
      <div class="field">
        <div class="label-row">
          <label for="pw">Kata sandi</label>
          <RouterLink :to="{ name: 'forgot', query: email.trim() ? { email: email.trim() } : {} }" class="forgot">Lupa kata sandi?</RouterLink>
        </div>
        <div class="with-icon">
          <Lock :size="18" class="lead" aria-hidden="true" />
          <PasswordInput id="pw" v-model="password" autocomplete="current-password" placeholder="Kata sandi" :invalid="!!error" />
        </div>
      </div>

      <div id="login-error" class="err-box" role="alert" aria-live="polite">
        <template v-if="error"><AlertCircle :size="17" aria-hidden="true" /> {{ error }}</template>
      </div>

      <button class="btn btn-primary btn-block submit" :disabled="loading" :aria-busy="loading">
        <Loader2 v-if="loading" :size="18" class="spin" aria-hidden="true" />
        {{ loading ? 'Memproses…' : 'Masuk' }}
        <ArrowRight v-if="!loading" :size="18" aria-hidden="true" />
      </button>
    </form>

    <div class="or" role="separator"><span>atau</span></div>
    <GoogleSignInButton text="signin_with" :disabled="loading" @credential="onGoogle" @error="(m) => (error = m)" />

    <div class="or" role="separator"><span>Belum punya akun?</span></div>
    <RouterLink to="/daftar" class="btn btn-ghost btn-block alt-btn">Daftarkan usahamu, gratis</RouterLink>
  </AuthLayout>
</template>

<style scoped>
.eyebrow { display: inline-block; font-size: 0.85rem; font-weight: 800; letter-spacing: 0.01em; color: var(--accent-700); }
h1 { margin: 6px 0 6px; font-size: 1.9rem; letter-spacing: -0.035em; }
.sub { color: var(--muted); margin-bottom: 26px; }
.form { display: flex; flex-direction: column; gap: 16px; }
.field label { font-size: 0.86rem; }
.label-row { display: flex; align-items: baseline; justify-content: space-between; gap: 12px; }
.label-row label { font-weight: 650; color: var(--ink-2); }
.forgot { font-size: 0.84rem; font-weight: 700; color: var(--brand); text-decoration: none; }
.forgot:hover { text-decoration: underline; }

/* Ikon di dalam kolom (input & PasswordInput) */
.with-icon { position: relative; }
.lead { position: absolute; left: 14px; top: 50%; transform: translateY(-50%); color: var(--muted); pointer-events: none; z-index: 1; transition: color 0.15s; }
.with-icon:focus-within .lead { color: var(--brand); }
.with-icon .input,
.with-icon :deep(.input) { height: 50px; padding-left: 44px; border-radius: 14px; font-size: 1rem; background: var(--surface-2); }
.with-icon .input:focus,
.with-icon :deep(.input:focus) { background: var(--surface); }

.err-box:empty { display: none; }
.err-box { display: flex; align-items: center; gap: 8px; color: var(--danger); font-size: 0.88rem; font-weight: 600; }
.err-box:not(:empty) { padding: 10px 12px; border-radius: 12px; background: var(--danger-50); }

.submit { height: 52px; border-radius: 14px; font-size: 1rem; margin-top: 4px; box-shadow: 0 10px 24px -12px rgba(30, 122, 78, 0.65); }
.submit:hover:not(:disabled) { box-shadow: 0 14px 28px -12px rgba(30, 122, 78, 0.75); }
.spin { animation: spin 0.9s linear infinite; }
@keyframes spin { to { transform: rotate(360deg); } }

.or { display: flex; align-items: center; gap: 12px; margin: 24px 0 14px; color: var(--muted); font-size: 0.84rem; }
.or::before, .or::after { content: ''; flex: 1; height: 1px; background: var(--line); }
.alt-btn { height: 48px; border-radius: 14px; }

@media (prefers-reduced-motion: reduce) {
  .spin { animation: none; }
}
</style>
