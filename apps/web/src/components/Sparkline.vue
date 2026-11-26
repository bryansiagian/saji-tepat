<script setup lang="ts">
import { computed } from 'vue'

const props = withDefaults(defineProps<{ values: (number | null)[]; color: string; width?: number; height?: number }>(), {
  width: 96,
  height: 36,
})

const paths = computed(() => {
  const vals = props.values.map((v) => (v === null || v === undefined ? null : v))
  const known = vals.filter((v): v is number => v !== null)
  if (known.length < 2) return null
  const max = Math.max(...known)
  const min = Math.min(...known)
  const w = props.width
  const h = props.height
  const step = w / (vals.length - 1)
  const pts: [number, number][] = []
  vals.forEach((v, i) => {
    if (v === null) return
    pts.push([i * step, h - 4 - ((v - min) / (max - min || 1)) * (h - 8)])
  })
  const line = pts.map((p, i) => `${i ? 'L' : 'M'}${p[0].toFixed(1)} ${p[1].toFixed(1)}`).join(' ')
  const area = `${line} L${pts[pts.length - 1][0].toFixed(1)} ${h} L${pts[0][0].toFixed(1)} ${h} Z`
  return { line, area }
})
</script>

<template>
  <svg v-if="paths" :width="width" :height="height" :viewBox="`0 0 ${width} ${height}`" aria-hidden="true" class="spark">
    <path :d="paths.area" :fill="color" fill-opacity="0.12" />
    <path :d="paths.line" fill="none" :stroke="color" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" />
  </svg>
</template>

<style scoped>
.spark { display: block; flex: none; }
</style>
