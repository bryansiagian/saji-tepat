<script setup lang="ts">
import { ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { LogIn } from 'lucide-vue-next'
import AuthLayout from '../components/AuthLayout.vue'
import PasswordInput from '../components/PasswordInput.vue'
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
    const next = typeof route.query.next === 'string' && route.query.next.startsWith('/') ? route.query.next : '/dashboard'
    router.push(next)
  } catch (e) {
    error.value = e instanceof ApiError && e.status === 401 ? 'Email atau kata sandi salah.' : errMsg(e)
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <AuthLayout>
    <h1>Masuk ke tokomu</h1>
    <form class="stack" @submit.prevent="submit">
      <div class="field">
        <label for="email">Email</label>
        <input id="email" v-model="email" class="input" type="email" autocomplete="email" required placeholder="nama@usaha.id" />
      </div>
      <div class="field">
        <label for="pw">Kata sandi</label>
        <PasswordInput id="pw" v-model="password" autocomplete="current-password" />
      </div>
      <div v-if="error" class="alert danger" role="alert">{{ error }}</div>
      <button class="btn btn-primary btn-block" :disabled="loading"><LogIn :size="18" /> {{ loading ? 'Memproses…' : 'Masuk' }}</button>
    </form>
    <p class="alt">Belum punya akun? <RouterLink to="/daftar">Daftar gratis</RouterLink></p>
  </AuthLayout>
</template>

<style scoped>
h1 { margin-bottom: 24px; }
.alt { margin-top: 20px; text-align: center; font-size: 0.9rem; color: var(--muted); }
</style>
