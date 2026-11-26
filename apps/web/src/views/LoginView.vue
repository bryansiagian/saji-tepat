<script setup lang="ts">
import { ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { LogIn, Sparkles, ChevronRight } from 'lucide-vue-next'
import AuthLayout from '../components/AuthLayout.vue'
import { useAuth } from '../stores/auth'
import { ApiError, errMsg } from '../api/client'

const auth = useAuth()
const router = useRouter()
const route = useRoute()
const email = ref('')
const password = ref('')
const error = ref('')
const loading = ref(false)

async function submit() {
  error.value = ''
  loading.value = true
  try {
    await auth.login(email.value, password.value)
    const next = typeof route.query.next === 'string' && route.query.next.startsWith('/') ? route.query.next : '/'
    router.push(next)
  } catch (e) {
    error.value = e instanceof ApiError && e.status === 401 ? 'Email atau kata sandi salah.' : errMsg(e)
  } finally {
    loading.value = false
  }
}

function useDemo() {
  email.value = 'demo@sajitepat.id'
  password.value = 'sajitepat123'
}
</script>

<template>
  <AuthLayout>
    <h1>Masuk ke tokomu</h1>
    <p class="muted sub">Masuk untuk melihat rencana produksi hari ini.</p>
    <form class="stack" @submit.prevent="submit">
      <div class="field">
        <label for="email">Email</label>
        <input id="email" v-model="email" class="input" type="email" autocomplete="email" required placeholder="nama@usaha.id" />
      </div>
      <div class="field">
        <label for="pw">Kata sandi</label>
        <input id="pw" v-model="password" class="input" type="password" autocomplete="current-password" required />
      </div>
      <div v-if="error" class="alert danger" role="alert">{{ error }}</div>
      <button class="btn btn-primary btn-block" :disabled="loading"><LogIn :size="18" /> {{ loading ? 'Memproses…' : 'Masuk' }}</button>
    </form>
    <p class="alt">Belum punya akun? <RouterLink to="/daftar">Daftar gratis</RouterLink></p>
    <button type="button" class="demo" @click="useDemo">
      <span class="icon-box demo-ic"><Sparkles :size="18" /></span>
      <span class="demo-t"><b>Coba akun demo</b><span>Data simulasi 60 hari, siap dicoba</span></span>
      <ChevronRight :size="18" />
    </button>
  </AuthLayout>
</template>

<style scoped>
.sub { margin: 6px 0 26px; }
.alt { margin-top: 20px; text-align: center; font-size: 0.9rem; color: var(--muted); }
.demo {
  margin-top: 22px; width: 100%; text-align: left; display: flex; align-items: center; gap: 12px; cursor: pointer;
  padding: 12px 14px; border-radius: 16px; border: 1px solid var(--accent-100); background: var(--accent-50); font: inherit; color: var(--accent-700);
}
.demo:hover { border-color: var(--accent); }
.demo-ic { background: var(--accent-100); color: var(--accent-700); }
.demo-t { display: flex; flex-direction: column; flex: 1; color: var(--ink); }
.demo-t span { font-size: 0.82rem; color: var(--ink-2); }
</style>
