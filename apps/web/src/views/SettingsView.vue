<script setup lang="ts">
import { reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { Save, LogOut, ArrowRight, Store, KeyRound, Eye, EyeOff } from 'lucide-vue-next'
import { api, ApiError, errMsg } from '../api/client'
import { useAuth } from '../stores/auth'
import { toast } from '../lib/toast'

const auth = useAuth()
const router = useRouter()
const name = ref(auth.store?.name || '')
const buffer = ref(auth.store?.buffer_percent ?? 0)
const saving = ref(false)

const pw = reactive({ current: '', next: '', confirm: '' })
const pwErr = ref<Record<string, string>>({})
const pwBusy = ref(false)
const showPw = ref(false)

async function save() {
  saving.value = true
  try {
    await auth.updateStore({ name: name.value, buffer_percent: buffer.value })
    toast('Pengaturan disimpan.')
  } catch (e) {
    toast(errMsg(e), 'error')
  } finally {
    saving.value = false
  }
}

async function changePassword() {
  pwErr.value = {}
  if (pw.next.length < 8) pwErr.value.new_password = 'Minimal 8 karakter.'
  else if (pw.next !== pw.confirm) pwErr.value.confirm = 'Konfirmasi tidak sama.'
  if (!pw.current) pwErr.value.current_password = 'Isi kata sandi saat ini.'
  if (Object.keys(pwErr.value).length) return
  pwBusy.value = true
  try {
    await api.post('/api/v1/auth/password', { current_password: pw.current, new_password: pw.next })
    Object.assign(pw, { current: '', next: '', confirm: '' })
    toast('Kata sandi berhasil diubah.')
  } catch (e) {
    if (e instanceof ApiError && Object.keys(e.fields).length) pwErr.value = e.fields
    else toast(errMsg(e), 'error')
  } finally {
    pwBusy.value = false
  }
}

async function logout() {
  await auth.logout()
  router.push({ name: 'login' })
}
</script>

<template>
  <div class="page narrow">
    <div class="page-head"><div><h1>Pengaturan</h1><p>Profil toko dan keamanan akun.</p></div></div>

    <section class="card profile">
      <span class="pf-av"><Store :size="24" /></span>
      <div class="pf-t">
        <b>{{ auth.store?.name }}</b>
        <small>{{ auth.user?.name }}</small>
      </div>
      <button class="btn btn-ghost" @click="logout"><LogOut :size="16" /> Keluar</button>
    </section>

    <div class="grid grid-2">
      <section class="card">
        <div class="card-head"><h2>Toko</h2></div>
        <div class="stack">
          <div class="field"><label for="sn">Nama usaha</label><input id="sn" v-model="name" class="input" /></div>
          <div class="field">
            <label for="buf">Buffer produksi</label>
            <div class="row"><input id="buf" v-model.number="buffer" type="range" min="0" max="30" class="range" /><span class="badge green num">{{ buffer }}%</span></div>
            <div class="example">Estimasi <b class="num">40</b> porsi <ArrowRight :size="14" /> disarankan <b class="num">{{ Math.ceil(40 * (1 + buffer / 100)) }}</b> porsi</div>
          </div>
          <button class="btn btn-primary" :disabled="saving" @click="save"><Save :size="16" /> Simpan</button>
        </div>
      </section>

      <section class="card">
        <div class="card-head"><h2>Ubah kata sandi</h2><KeyRound :size="18" class="muted" /></div>
        <form class="stack" @submit.prevent="changePassword">
          <div class="field">
            <label for="pc">Kata sandi saat ini</label>
            <input id="pc" v-model="pw.current" :type="showPw ? 'text' : 'password'" class="input" :class="{ invalid: pwErr.current_password }" autocomplete="current-password" />
            <span v-if="pwErr.current_password" class="err">{{ pwErr.current_password }}</span>
          </div>
          <div class="field">
            <label for="pn">Kata sandi baru</label>
            <input id="pn" v-model="pw.next" :type="showPw ? 'text' : 'password'" class="input" :class="{ invalid: pwErr.new_password }" autocomplete="new-password" placeholder="Minimal 8 karakter" />
            <span v-if="pwErr.new_password" class="err">{{ pwErr.new_password }}</span>
          </div>
          <div class="field">
            <label for="pk">Ulangi kata sandi baru</label>
            <input id="pk" v-model="pw.confirm" :type="showPw ? 'text' : 'password'" class="input" :class="{ invalid: pwErr.confirm }" autocomplete="new-password" />
            <span v-if="pwErr.confirm" class="err">{{ pwErr.confirm }}</span>
          </div>
          <div class="row between">
            <button type="button" class="show" @click="showPw = !showPw">
              <component :is="showPw ? EyeOff : Eye" :size="15" /> {{ showPw ? 'Sembunyikan' : 'Tampilkan' }}
            </button>
            <button class="btn btn-primary" :disabled="pwBusy">{{ pwBusy ? 'Menyimpan…' : 'Ubah kata sandi' }}</button>
          </div>
        </form>
      </section>
    </div>
  </div>
</template>

<style scoped>
.narrow { max-width: 980px; }
.profile { display: flex; align-items: center; gap: 14px; margin-bottom: 16px; }
.pf-av { width: 52px; height: 52px; border-radius: 16px; background: var(--brand-50); color: var(--brand); display: grid; place-items: center; flex: none; }
.pf-t { flex: 1; display: flex; flex-direction: column; min-width: 0; }
.pf-t b { font-size: 1.05rem; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.pf-t small { color: var(--muted); font-size: 0.84rem; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.range { flex: 1; accent-color: var(--brand); }
.example { display: flex; align-items: center; gap: 5px; padding: 10px 12px; border-radius: 12px; background: var(--accent-50); color: var(--accent-700); font-size: 0.82rem; flex-wrap: wrap; }
.example b { color: var(--ink); }
.show { display: inline-flex; align-items: center; gap: 6px; border: 0; background: none; font: inherit; font-size: 0.84rem; font-weight: 650; color: var(--muted); cursor: pointer; padding: 0; }
</style>
