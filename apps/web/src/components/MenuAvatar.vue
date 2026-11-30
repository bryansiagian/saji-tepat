<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { mediaUrl } from '../api/client'
import { useAuth } from '../stores/auth'

/** Foto menu dengan fallback inisial 2 huruf jika belum ada foto atau gagal dimuat. */
const props = withDefaults(defineProps<{
  name: string
  menuId?: string | null
  photoUrl?: string | null
  tone?: 'o' | 'g'
  size?: number
  radius?: number
}>(), { tone: 'o', size: 40, radius: 12 })

const auth = useAuth()
const broken = ref(false)

const resolvedUrl = computed(() => {
  if (props.photoUrl !== undefined) return props.photoUrl
  if (!props.menuId) return null
  return auth.menus.find((m) => m.id === props.menuId)?.photo_url ?? null
})

watch(resolvedUrl, () => { broken.value = false })

const initials = computed(() =>
  props.name.split(/\s+/).filter(Boolean).map((w) => w[0]).slice(0, 2).join('').toUpperCase() || '?'
)
</script>

<template>
  <span
    class="menu-av"
    :class="tone"
    :style="{
      width: size + 'px',
      height: size + 'px',
      borderRadius: radius + 'px',
      fontSize: Math.max(10, Math.round(size * 0.34)) + 'px',
    }"
  >
    <img
      v-if="resolvedUrl && !broken"
      :src="mediaUrl(resolvedUrl) ?? ''"
      :alt="`Foto ${name}`"
      loading="lazy"
      @error="broken = true"
    />
    <template v-else>{{ initials }}</template>
  </span>
</template>

<style scoped>
.menu-av {
  display: grid;
  place-items: center;
  font-weight: 800;
  flex: none;
  overflow: hidden;
  background: var(--accent-50);
  color: var(--accent-700);
}
.menu-av.g {
  background: var(--brand-50);
  color: var(--brand);
}
.menu-av img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  display: block;
}
</style>
