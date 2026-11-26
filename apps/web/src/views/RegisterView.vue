<script setup lang="ts">
import { reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { UserPlus } from 'lucide-vue-next'
import AuthLayout from '../components/AuthLayout.vue'
import { useAuth } from '../stores/auth'
import { ApiError, errMsg } from '../api/client'

const auth = useAuth()
const router = useRouter()
const form = reactive({ name: '', email: '', password: '', store_name: '' })
const fields = ref<Record<string, string>>({})
const error = ref('')
const loading = ref(false)

async function submit() {
  error.value = ''
  fields.value = {}
  loading.value = true
  try {
    await auth.register(form)
    router.push({ name: 'onboarding' })
  } catch (e) {
    if (e instanceof ApiError && Object.keys(e.fields).length) fields.value = e.fields
    else error.value = errMsg(e)
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <AuthLayout>
    <h1>Daftarkan usaha Anda</h1>
    <p class="muted sub">Satu akun untuk satu kantin/katering. Gratis untuk dicoba.</p>
    <form class="stack" novalidate @submit.prevent="submit">
      <div class="field">
        <label for="name">Nama Anda</label>
        <input id="name" v-model="form.name" class="input" :class="{ invalid: fields.name }" autocomplete="name" placeholder="Mis. Sari Wulandari" />
        <span v-if="fields.name" class="err">{{ fields.name }}</span>
      </div>
      <div class="field">
        <label for="store">Nama usaha</label>
        <input id="store" v-model="form.store_name" class="input" :class="{ invalid: fields.store_name }" placeholder="Mis. Kantin Bu Sari" />
        <span v-if="fields.store_name" class="err">{{ fields.store_name }}</span>
      </div>
      <div class="field">
        <label for="email">Email</label>
        <input id="email" v-model="form.email" class="input" :class="{ invalid: fields.email }" type="email" autocomplete="email" placeholder="nama@usaha.id" />
        <span v-if="fields.email" class="err">{{ fields.email }}</span>
      </div>
      <div class="field">
        <label for="pw">Kata sandi</label>
        <input id="pw" v-model="form.password" class="input" :class="{ invalid: fields.password }" type="password" autocomplete="new-password" />
        <span v-if="fields.password" class="err">{{ fields.password }}</span>
        <span v-else class="hint">Minimal 8 karakter.</span>
      </div>
      <div v-if="error" class="alert danger" role="alert">{{ error }}</div>
      <button class="btn btn-primary btn-block" :disabled="loading"><UserPlus :size="18" /> {{ loading ? 'Mendaftarkan…' : 'Buat akun' }}</button>
    </form>
    <p class="alt">Sudah punya akun? <RouterLink to="/masuk">Masuk</RouterLink></p>
  </AuthLayout>
</template>

<style scoped>
.sub { margin: 6px 0 26px; }
.alt { margin-top: 20px; text-align: center; font-size: 0.9rem; color: var(--muted); }
</style>
