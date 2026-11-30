<script setup lang="ts">
import { onMounted, onUnmounted, ref } from 'vue'
import { GOOGLE_CLIENT_ID, loadGoogleIdentity } from '../lib/google'

const props = withDefaults(defineProps<{
  text?: 'signin_with' | 'signup_with' | 'continue_with'
  disabled?: boolean
}>(), {
  text: 'continue_with',
  disabled: false,
})

const emit = defineEmits<{
  credential: [idToken: string]
  error: [message: string]
}>()

const host = ref<HTMLElement | null>(null)
const ready = ref(false)
const loadErr = ref('')

async function mountButton() {
  if (!host.value) return
  loadErr.value = ''
  try {
    const gsi = await loadGoogleIdentity()
    if (!host.value) return
    host.value.innerHTML = ''
    gsi.initialize({
      client_id: GOOGLE_CLIENT_ID,
      callback: (resp) => {
        if (resp?.credential) emit('credential', resp.credential)
        else emit('error', 'Gagal mendapatkan token dari Google.')
      },
    })
    const width = Math.min(Math.max(host.value.clientWidth || 320, 220), 400)
    gsi.renderButton(host.value, {
      theme: 'outline',
      size: 'large',
      shape: 'pill',
      text: props.text,
      width,
      locale: 'id',
    })
    ready.value = true
  } catch (e) {
    loadErr.value = e instanceof Error ? e.message : 'Gagal memuat tombol Google.'
  }
}

let ro: ResizeObserver | null = null
onMounted(() => {
  mountButton()
  if (host.value && typeof ResizeObserver !== 'undefined') {
    let lastW = host.value.clientWidth
    ro = new ResizeObserver(() => {
      const w = host.value?.clientWidth || 0
      if (w > 0 && Math.abs(w - lastW) > 24) {
        lastW = w
        mountButton()
      }
    })
    ro.observe(host.value)
  }
})
onUnmounted(() => ro?.disconnect())
</script>

<template>
  <div class="gsi-wrap" :class="{ disabled }">
    <div ref="host" class="gsi-host" />
    <div v-if="!ready && !loadErr" class="gsi-skel" aria-hidden="true">Memuat tombol Google…</div>
    <p v-if="loadErr" class="gsi-err">{{ loadErr }}</p>
  </div>
</template>

<style scoped>
.gsi-wrap { position: relative; width: 100%; display: flex; flex-direction: column; align-items: center; }
.gsi-wrap.disabled { opacity: 0.6; pointer-events: none; }
.gsi-host { width: 100%; display: flex; justify-content: center; min-height: 42px; }
.gsi-skel {
  width: 100%; height: 42px; border-radius: 99px; border: 1px solid var(--line);
  background: var(--surface-2); display: flex; align-items: center; justify-content: center;
  font-size: 0.85rem; color: var(--muted); font-weight: 600;
}
.gsi-err { margin: 4px 0 0; font-size: 0.8rem; color: var(--muted); text-align: center; }
</style>
