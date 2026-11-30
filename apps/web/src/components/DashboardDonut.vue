<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { ArcElement, Chart as ChartJS, Tooltip } from 'chart.js'
import { Doughnut } from 'vue-chartjs'
import type { MenuTotals, Totals } from '../api/types'
import { num, pct } from '../lib/format'

ChartJS.register(ArcElement, Tooltip)

const props = defineProps<{
  totals: Totals
  perMenu: MenuTotals[]
  range: number
}>()

const mode = ref<'production' | 'menu'>('production')
const selectedMenuId = ref<string>('all')
const hiddenKeys = ref<Set<string>>(new Set())
const hovered = ref<{ label: string; detail: string; color: string } | null>(null)

const css = (v: string) => getComputedStyle(document.documentElement).getPropertyValue(v).trim()

interface Slice {
  key: string
  label: string
  value: number
  detail: string
  color: string
  hidden: boolean
  share: number
}

const MENU_COLORS = ['#1e7a4e', '#e8743b', '#55799c', '#d9a23a', '#7e5bb5', '#8c9690']

const menuOptions = computed(() =>
  [...props.perMenu].sort((a, b) => a.menu_name.localeCompare(b.menu_name, 'id')),
)

watch(menuOptions, (list) => {
  if (selectedMenuId.value !== 'all' && !list.some((m) => m.menu_id === selectedMenuId.value)) {
    selectedMenuId.value = 'all'
  }
})

function toggle(key: string) {
  const next = new Set(hiddenKeys.value)
  if (next.has(key)) next.delete(key)
  else next.add(key)
  hiddenKeys.value = next
  hovered.value = null
}

function setMode(next: 'production' | 'menu') {
  mode.value = next
  hovered.value = null
}

const activeSource = computed<Totals>(() => {
  if (selectedMenuId.value === 'all') return props.totals
  return props.perMenu.find((m) => m.menu_id === selectedMenuId.value) ?? props.totals
})

const rawSlices = computed(() => {
  if (mode.value === 'production') {
    const src = activeSource.value
    const sold = Math.max(src.sold ?? 0, 0)
    const wasted = Math.max(src.wasted ?? 0, 0)
    const safeUnsold = Math.max((src.unsold ?? 0) - wasted, 0)
    return [
      { key: 'prod:sold', label: 'Terjual', value: sold, detail: '', color: css('--c-sold') || '#1e7a4e' },
      { key: 'prod:unsold', label: 'Masih layak', value: safeUnsold, detail: '', color: css('--c-unsold') || '#d9a23a' },
      { key: 'prod:wasted', label: 'Terbuang', value: wasted, detail: '', color: css('--c-wasted') || '#c2412f' },
    ]
  }

  const ranked = [...props.perMenu]
    .filter((m) => m.sold > 0)
    .sort((a, b) => b.sold - a.sold)

  const formatMenuDetail = (m: MenuTotals) => {
    const parts = [`Terjual ${num(m.sold)}`]
    if (m.unsold_known && m.wasted_known) parts.push(`Layak ${num(Math.max(m.unsold - m.wasted, 0))}`)
    if (m.wasted_known) parts.push(`Buang ${num(m.wasted)}`)
    return parts.join(' · ')
  }

  const limit = ranked.length > 5 ? 4 : 5
  const out = ranked.slice(0, limit).map((m, i) => ({
    key: `menu:${m.menu_id}`,
    label: m.menu_name,
    value: m.sold,
    detail: formatMenuDetail(m),
    color: MENU_COLORS[i % MENU_COLORS.length],
  }))
  if (ranked.length > 5) {
    const restList = ranked.slice(limit)
    const restSold = restList.reduce((s, m) => s + m.sold, 0)
    const restLayak = restList.reduce((s, m) => s + (m.unsold_known && m.wasted_known ? Math.max(m.unsold - m.wasted, 0) : 0), 0)
    const restWasted = restList.reduce((s, m) => s + (m.wasted_known ? m.wasted : 0), 0)
    out.push({
      key: 'menu:other',
      label: 'Lainnya',
      value: restSold,
      detail: `Terjual ${num(restSold)} · Layak ${num(restLayak)} · Buang ${num(restWasted)}`,
      color: MENU_COLORS[5],
    })
  }
  return out
})

const model = computed(() => {
  const rawTotal = rawSlices.value.reduce((s, x) => s + x.value, 0)
  const visibleTotal = rawSlices.value.reduce((s, x) => (hiddenKeys.value.has(x.key) ? s : s + x.value), 0)

  const slices: Slice[] = rawSlices.value.map((x) => {
    const hidden = hiddenKeys.value.has(x.key)
    const share = !hidden && visibleTotal > 0 ? (x.value / visibleTotal) * 100 : 0
    return { ...x, hidden, share }
  })

  const visibleSlices = slices.filter((s) => !s.hidden && s.value > 0)

  let centerMain = '—'
  let centerSub = mode.value === 'production' ? 'Terjual' : 'Porsi'
  if (rawTotal > 0 && visibleTotal === 0) {
    centerMain = '0'
    centerSub = 'Disembunyikan'
  } else if (visibleTotal > 0) {
    if (mode.value === 'production') {
      const soldSlice = visibleSlices.find((s) => s.key === 'prod:sold')
      centerMain = soldSlice ? pct(soldSlice.share) : num(visibleTotal)
      centerSub = soldSlice ? 'Terjual' : 'Porsi'
    } else {
      centerMain = num(visibleTotal)
      centerSub = 'Porsi'
    }
  }

  return { rawTotal, visibleTotal, slices, visibleSlices, centerMain, centerSub }
})

const chartData = computed(() => {
  const active = model.value.visibleSlices
  if (!active.length) {
    return {
      labels: ['Kosong'],
      datasets: [{ data: [1], backgroundColor: [css('--line') || '#ece6db'], borderWidth: 0 }],
    }
  }
  return {
    labels: active.map((s) => s.label),
    datasets: [
      {
        data: active.map((s) => s.value),
        backgroundColor: active.map((s) => s.color),
        borderColor: css('--surface') || '#ffffff',
        borderWidth: 2,
        hoverOffset: 3,
      },
    ],
  }
})

const options = computed(() => ({
  responsive: true,
  maintainAspectRatio: false,
  cutout: '69%',
  plugins: {
    legend: { display: false },
    tooltip: {
      enabled: false,
      external: (ctx: { tooltip: { opacity: number; dataPoints?: { dataIndex: number }[] } }) => {
        const tip = ctx.tooltip
        if (!tip || tip.opacity === 0 || !tip.dataPoints?.length || !model.value.visibleSlices.length) {
          hovered.value = null
          return
        }
        const s = model.value.visibleSlices[tip.dataPoints[0].dataIndex]
        if (!s) {
          hovered.value = null
          return
        }
        const detail = mode.value === 'production'
          ? `${num(s.value)} porsi (${pct(s.share)})`
          : `${s.detail} (${pct(s.share)})`
        hovered.value = { label: s.label, detail, color: s.color }
      },
    },
  },
}))
</script>

<template>
  <section class="card donut-card">
    <div class="d-head">
      <div>
        <h2>Komposisi</h2>
        <small>{{ range }} hari terakhir</small>
      </div>
      <div class="d-seg" role="group" aria-label="Tampilan komposisi">
        <button type="button" :class="{ on: mode === 'production' }" @click="setMode('production')">Produksi</button>
        <button type="button" :class="{ on: mode === 'menu' }" @click="setMode('menu')">Per menu</button>
      </div>
    </div>

    <div v-if="mode === 'production' && menuOptions.length" class="d-filter">
      <label class="sr-only" for="donut-menu-sel">Pilih menu</label>
      <select id="donut-menu-sel" v-model="selectedMenuId" class="d-menu-sel" @change="hovered = null">
        <option value="all">Semua menu ({{ menuOptions.length }})</option>
        <option v-for="m in menuOptions" :key="m.menu_id" :value="m.menu_id">{{ m.menu_name }}</option>
      </select>
    </div>

    <div v-if="model.rawTotal > 0" class="d-body">
      <div class="donut-wrap">
        <div v-if="hovered" class="d-tip" role="status">
          <i :style="{ background: hovered.color }" />
          <b>{{ hovered.label }}</b>
          <span class="num">{{ hovered.detail }}</span>
        </div>

        <Doughnut :data="(chartData as never)" :options="(options as never)" />
        <div class="donut-center">
          <b class="num">{{ model.centerMain }}</b>
          <span>{{ model.centerSub }}</span>
        </div>
      </div>

      <ul class="d-legend">
        <li v-for="s in model.slices" :key="s.key">
          <button
            type="button"
            class="d-item"
            :class="{ off: s.hidden }"
            :aria-pressed="!s.hidden"
            :title="s.hidden ? `Tampilkan ${s.label}` : `Sembunyikan ${s.label}`"
            @click="toggle(s.key)"
          >
            <i :style="{ background: s.color }" />
            <span class="d-lbl">{{ s.label }}</span>
            <span class="num d-vals">
              <template v-if="s.hidden">—</template>
              <template v-else><b>{{ num(s.value) }}</b><small>{{ pct(s.share) }}</small></template>
            </span>
          </button>
        </li>
      </ul>
    </div>

    <p v-else class="d-empty">Belum ada data porsi pada rentang {{ range }} hari ini.</p>
  </section>
</template>

<style scoped>
.donut-card { display: flex; flex-direction: column; gap: 12px; }
.d-head { display: flex; align-items: flex-start; justify-content: space-between; gap: 8px; }
.d-head h2 { margin: 0; font-size: 1rem; }
.d-head small { display: block; font-size: 0.74rem; color: var(--muted); font-weight: 500; margin-top: 1px; }

.d-seg { display: inline-flex; background: var(--surface-2); border: 1px solid var(--line); border-radius: 10px; padding: 2px; gap: 2px; flex: none; }
.d-seg button {
  border: 0; background: transparent; font: inherit; font-size: 0.72rem; font-weight: 700;
  color: var(--muted); padding: 4px 8px; border-radius: 7px; cursor: pointer; white-space: nowrap;
}
.d-seg button.on { background: var(--brand-50); color: var(--brand-700); }

.d-filter { display: flex; }
.d-menu-sel {
  width: 100%; height: 34px; padding: 0 10px; border-radius: 10px;
  border: 1px solid var(--line); background: var(--surface-2); color: var(--ink);
  font: inherit; font-size: 0.8rem; font-weight: 650; cursor: pointer;
}
.d-menu-sel:focus { outline: none; border-color: var(--brand); }

.d-body { display: flex; align-items: center; gap: 14px; }
.donut-wrap { position: relative; width: 112px; height: 112px; flex: none; }
.donut-center {
  position: absolute; inset: 0; display: flex; flex-direction: column;
  align-items: center; justify-content: center; pointer-events: none; text-align: center; padding: 12px;
}
.donut-center b { font-size: 1.02rem; font-weight: 800; letter-spacing: -0.03em; line-height: 1.1; color: var(--ink); }
.donut-center span { font-size: 0.65rem; font-weight: 650; color: var(--muted); margin-top: 2px; }

.d-tip {
  position: absolute;
  bottom: calc(100% + 8px);
  left: 0;
  z-index: 20;
  max-width: 300px;
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 6px 10px;
  border-radius: 10px;
  background: var(--ink);
  color: #fff;
  font-size: 0.75rem;
  white-space: nowrap;
  pointer-events: none;
  box-shadow: var(--shadow);
}
.d-tip i { width: 8px; height: 8px; border-radius: 50%; flex: none; }
.d-tip b { font-weight: 700; min-width: 0; overflow: hidden; text-overflow: ellipsis; }
.d-tip span { color: rgba(255, 255, 255, 0.88); font-weight: 600; flex: none; }

.d-legend { list-style: none; margin: 0; padding: 0; flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px; }
.d-item {
  width: 100%; border: 0; background: transparent; font: inherit;
  display: flex; align-items: center; gap: 6px; padding: 3px 5px; border-radius: 8px;
  font-size: 0.78rem; cursor: pointer; text-align: left; min-width: 0; transition: background 0.12s, opacity 0.12s;
}
.d-item:hover { background: var(--surface-2); }
.d-item i { width: 8px; height: 8px; border-radius: 50%; flex: none; }
.d-lbl { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: var(--ink-2); font-weight: 550; }
.d-vals { display: inline-flex; align-items: baseline; gap: 5px; flex: none; }
.d-vals b { font-size: 0.78rem; font-weight: 750; color: var(--ink); }
.d-vals small { font-size: 0.7rem; font-weight: 600; color: var(--muted); min-width: 34px; text-align: right; }
.d-item.off { opacity: 0.45; }
.d-item.off .d-lbl { text-decoration: line-through; }

.d-empty { margin: 0; padding: 14px 0; font-size: 0.84rem; color: var(--muted); text-align: center; }

@media (max-width: 360px) {
  .d-body { flex-direction: column; align-items: stretch; }
  .donut-wrap { align-self: center; }
  .d-tip { left: 50%; transform: translateX(-50%); }
}
</style>
