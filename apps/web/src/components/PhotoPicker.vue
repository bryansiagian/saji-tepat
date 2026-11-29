<script setup lang="ts">
import { ref } from 'vue'
import { Camera, Trash2, ImagePlus } from 'lucide-vue-next'
import { mediaUrl } from '../api/client'
import { toast } from '../lib/toast'

/**
 * Kotak foto yang bisa diklik untuk memilih file (JPG/PNG/WEBP), plus tombol Ganti / Hapus.
 * `url` boleh path server ("/media/…") atau URL pratinjau lokal ("blob:…").
 */
const props = withDefaults(defineProps<{ url?: string | null; size?: number; radius?: number; busy?: boolean; label?: string; compact?: boolean }>(), {
  url: null, size: 72, radius: 18, busy: false, label: 'Foto', compact: false,
})
const emit = defineEmits<{ pick: [file: File]; remove: [] }>()
defineExpose({ open: () => open() })
const input = ref<HTMLInputElement | null>(null)
const MAX = 10 * 1024 * 1024
const TYPES = ['image/jpeg', 'image/png', 'image/webp']

function open() {
  if (!props.busy) input.value?.click()
}
function onFile(e: Event) {
  const el = e.target as HTMLInputElement
  const f = el.files?.[0]
  el.value = '' // agar file yang sama bisa dipilih lagi
  if (!f) return
  if (!TYPES.includes(f.type)) return toast('Foto harus berformat JPG, PNG, atau WEBP.', 'error')
  if (f.size > MAX) return toast('Ukuran foto maksimal 10 MB.', 'error')
  emit('pick', f)
}
</script>

<template>
  <div class="pp" :class="{ compact }">
    <button
      type="button" class="box" :style="{ width: size + 'px', height: size + 'px', borderRadius: radius + 'px' }"
      :aria-label="url ? `${label}: ganti foto` : `${label}: tambah foto`" :disabled="busy" @click="open"
    >
      <img v-if="url" :src="mediaUrl(url) ?? ''" :alt="label" />
      <span v-else class="fallback"><slot><ImagePlus :size="Math.round(size * 0.34)" aria-hidden="true" /></slot></span>
      <span v-if="busy" class="busy" aria-hidden="true"><span class="spin" /></span>
      <span v-else class="cam-badge" aria-hidden="true"><Camera :size="12" /></span>
    </button>
    <div v-if="!compact" class="acts">
      <button type="button" class="link" :disabled="busy" @click="open">{{ url ? 'Ganti foto' : 'Tambah foto' }}</button>
      <button v-if="url" type="button" class="link danger" :disabled="busy" @click="emit('remove')"><Trash2 :size="13" /> Hapus</button>
    </div>
    <input ref="input" type="file" accept="image/jpeg,image/png,image/webp" class="sr-only" tabindex="-1" @change="onFile" />
  </div>
</template>

<style scoped>
.pp { display: flex; align-items: center; gap: 14px; }
.box { position: relative; flex: none; padding: 0; border: 0; overflow: visible; cursor: pointer; background: var(--brand-50); color: var(--brand); display: grid; place-items: center; }
.box img, .fallback { width: 100%; height: 100%; border-radius: inherit; }
.box img { object-fit: cover; display: block; }
.fallback { display: grid; place-items: center; }
.box:focus-visible { outline: none; box-shadow: var(--focus); }
.box:disabled { cursor: progress; }
.cam-badge { position: absolute; right: -5px; bottom: -5px; width: 24px; height: 24px; padding: 0; line-height: 0; border-radius: 50%; background: var(--brand); color: #fff; display: grid; place-items: center; border: 2px solid var(--surface); }
.busy { position: absolute; inset: 0; border-radius: inherit; background: rgba(0, 0, 0, 0.35); display: grid; place-items: center; }
.spin { width: 20px; height: 20px; border-radius: 50%; border: 2.5px solid rgba(255, 255, 255, 0.4); border-top-color: #fff; animation: spin 0.8s linear infinite; }
@keyframes spin { to { transform: rotate(360deg); } }
.acts { display: flex; flex-direction: column; align-items: flex-start; gap: 4px; }
.link { border: 0; background: none; padding: 0; font: inherit; font-size: 0.86rem; font-weight: 700; color: var(--brand); cursor: pointer; display: inline-flex; align-items: center; gap: 4px; }
.link:hover:not(:disabled) { text-decoration: underline; }
.link.danger { color: var(--danger); }
.link:disabled { opacity: 0.5; cursor: progress; }
@media (prefers-reduced-motion: reduce) { .spin { animation-duration: 2s; } }
</style>
