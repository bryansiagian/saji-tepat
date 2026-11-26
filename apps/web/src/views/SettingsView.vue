<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { Save, LogOut, ShieldCheck, ScrollText } from 'lucide-vue-next'
import { api, errMsg, API_BASE } from '../api/client'
import type { AuditEvent } from '../api/types'
import { useAuth } from '../stores/auth'
import { dateTime } from '../lib/format'
import { toast } from '../lib/toast'

const auth = useAuth()
const router = useRouter()
const name = ref(auth.store?.name || '')
const buffer = ref(auth.store?.buffer_percent ?? 0)
const saving = ref(false)
const events = ref<AuditEvent[]>([])

const EVENT_LABEL: Record<string, string> = {
  'auth.register': 'Mendaftar', 'auth.login': 'Masuk', 'store.update': 'Mengubah pengaturan toko',
  'menu.create': 'Menambah menu', 'menu.update': 'Mengubah menu', 'menu.deleted': 'Menghapus menu', 'menu.deactivated': 'Menonaktifkan menu',
  'daily_record.created': 'Menambah rekap', 'daily_record.updated': 'Mengubah rekap', 'daily_record.delete': 'Menghapus rekap',
  'import.commit': 'Menyimpan impor CSV', 'recommendation.decide': 'Memutuskan rencana produksi',
  'ledger_scan.create': 'Mengunggah foto buku', 'ledger_scan.confirm': 'Mengonfirmasi hasil scan', 'seed.simulation': 'Membuat data simulasi',
}

onMounted(async () => {
  try { events.value = (await api.get<{ events: AuditEvent[] }>('/api/v1/audit-events')).events } catch { /* abaikan */ }
})

async function save() {
  saving.value = true
  try {
    await auth.updateStore({ name: name.value, buffer_percent: buffer.value })
    toast('Pengaturan disimpan. Rekomendasi yang belum diputuskan akan memakai buffer baru.')
  } catch (e) {
    toast(errMsg(e), 'error')
  } finally {
    saving.value = false
  }
}

function describe(e: AuditEvent) {
  const m = e.metadata as Record<string, unknown>
  if (e.type.startsWith('daily_record')) return `${m.business_date ?? ''} · sumber ${m.source ?? '-'}`
  if (e.type === 'import.commit') return `${m.created ?? 0} baru, ${m.replaced ?? 0} diganti, ${m.skipped ?? 0} dilewati`
  if (e.type === 'recommendation.decide') return m.overridden ? `diubah: ${m.recommended ?? '—'} → ${m.final}` : `disetujui: ${m.final}`
  return ''
}

async function logout() {
  await auth.logout()
  router.push({ name: 'login' })
}
</script>

<template>
  <div class="page">
    <div class="page-head"><div><h1>Pengaturan</h1><p>Pengaturan toko dan jejak perubahan data.</p></div></div>
    <div class="grid grid-3">
      <div class="stack">
        <section class="card">
          <div class="card-head"><h2>Toko</h2></div>
          <div class="stack">
            <div class="field"><label for="sn">Nama usaha</label><input id="sn" v-model="name" class="input" /></div>
            <div class="field">
              <label for="buf">Buffer produksi</label>
              <div class="row"><input id="buf" v-model.number="buffer" type="range" min="0" max="30" class="range" /><span class="badge green num">{{ buffer }}%</span></div>
              <span class="hint">Ditambahkan di atas estimasi statistik. Nilai besar mengurangi risiko kehabisan tetapi menambah potensi sisa.</span>
            </div>
            <div class="field"><label>Zona waktu</label><input class="input" :value="auth.store?.timezone" disabled /></div>
            <button class="btn btn-primary" :disabled="saving" @click="save"><Save :size="16" /> Simpan</button>
          </div>
        </section>
        <section class="card">
          <div class="card-head"><h2>Akun</h2></div>
          <p><b>{{ auth.user?.name }}</b></p>
          <p class="muted small">{{ auth.user?.email }}</p>
          <hr class="divider" />
          <p class="muted small sec"><ShieldCheck :size="15" /> Data toko Anda terisolasi di server dan tidak bisa diakses toko lain.</p>
          <p class="muted small">Server API: <code>{{ API_BASE }}</code></p>
          <button class="btn btn-ghost btn-block logout" @click="logout"><LogOut :size="16" /> Keluar</button>
        </section>
      </div>

      <section class="card pad-0 span-2">
        <div class="card-head pad"><div><h2><ScrollText :size="18" style="vertical-align: -3px" /> Log audit</h2><p>100 aktivitas terakhir, termasuk perubahan data riwayat.</p></div></div>
        <ul class="audit">
          <li v-for="e in events" :key="e.id">
            <span class="dot" :style="{ background: e.type.includes('delete') ? 'var(--danger)' : e.type.includes('update') ? 'var(--accent)' : 'var(--brand)' }" />
            <div>
              <b>{{ EVENT_LABEL[e.type] || e.type }}</b>
              <span v-if="describe(e)" class="muted small"> · {{ describe(e) }}</span>
              <div class="muted small">{{ e.actor_name || 'Sistem' }} · {{ dateTime(e.created_at) }}</div>
            </div>
          </li>
          <li v-if="!events.length" class="muted">Belum ada aktivitas.</li>
        </ul>
      </section>
    </div>
  </div>
</template>

<style scoped>
.range { flex: 1; accent-color: var(--brand); }
.sec { display: flex; gap: 6px; align-items: flex-start; margin-bottom: 8px; }
.logout { margin-top: 14px; }
code { background: var(--line-2); padding: 1px 6px; border-radius: 6px; font-size: 0.78rem; word-break: break-all; }
.pad { padding: 18px 20px 6px; }
.audit { list-style: none; margin: 0; padding: 0 20px 16px; max-height: 640px; overflow-y: auto; }
.audit li { display: flex; gap: 12px; padding: 10px 0; border-bottom: 1px solid var(--line-2); font-size: 0.88rem; align-items: flex-start; }
.audit .dot { margin-top: 7px; }
</style>
