<script setup lang="ts">
import { computed } from 'vue'
import { Chart as ChartJS, CategoryScale, LinearScale, BarElement, PointElement, LineElement, Tooltip, Legend } from 'chart.js'
import { Bar } from 'vue-chartjs'
import type { DayPoint } from '../api/types'
import { dayShort, weekdayName } from '../lib/format'

ChartJS.register(CategoryScale, LinearScale, BarElement, PointElement, LineElement, Tooltip, Legend)

const props = defineProps<{ series: DayPoint[] }>()

const css = (v: string) => getComputedStyle(document.documentElement).getPropertyValue(v).trim()

/** Sisa layak = tidak terjual − terbuang (hanya bila keduanya tercatat). */
const remaining = (p: DayPoint) => (p.unsold !== null && p.wasted !== null ? Math.max(p.unsold - p.wasted, 0) : null)

const data = computed(() => ({
  labels: props.series.map((p) => dayShort(p.date)),
  datasets: [
    { label: 'Terjual', data: props.series.map((p) => p.sold), backgroundColor: css('--c-sold'), stack: 's', borderSkipped: false, borderRadius: 0, maxBarThickness: 26 },
    { label: 'Sisa layak', data: props.series.map(remaining), backgroundColor: css('--c-unsold'), stack: 's', borderRadius: 0, maxBarThickness: 26 },
    {
      label: 'Terbuang', data: props.series.map((p) => p.wasted), backgroundColor: css('--c-wasted'), stack: 's', maxBarThickness: 26,
      borderRadius: { topLeft: 6, topRight: 6, bottomLeft: 0, bottomRight: 0 }, borderSkipped: false,
    },
  ],
}))

/** Titik ungu di atas batang untuk hari dengan stok habis. */
const stockoutPlugin = {
  id: 'stockoutDots',
  afterDatasetsDraw(chart: ChartJS) {
    const { ctx } = chart
    const meta = chart.getDatasetMeta(chart.data.datasets.length - 1)
    const metaSold = chart.getDatasetMeta(0)
    props.series.forEach((p, i) => {
      if (!p.stockout_menus) return
      const el = (meta.data[i] ?? metaSold.data[i]) as unknown as { x: number; y: number } | undefined
      if (!el) return
      const top = Math.min(...[0, 1, 2].map((d) => (chart.getDatasetMeta(d).data[i] as unknown as { y: number } | undefined)?.y ?? Infinity))
      ctx.save()
      ctx.fillStyle = css('--c-stockout')
      ctx.beginPath()
      ctx.arc(el.x, top - 9, 4, 0, Math.PI * 2)
      ctx.fill()
      ctx.restore()
    })
  },
}

const options = computed(() => ({
  responsive: true,
  maintainAspectRatio: false,
  interaction: { mode: 'index' as const, intersect: false },
  layout: { padding: { top: 14 } },
  plugins: {
    legend: { display: false },
    tooltip: {
      backgroundColor: css('--ink'),
      padding: 10,
      cornerRadius: 10,
      titleFont: { family: css('--font'), weight: 700 },
      bodyFont: { family: css('--font') },
      callbacks: {
        title: (items: { dataIndex: number }[]) => {
          const p = props.series[items[0].dataIndex]
          return `${weekdayName(p.date)}, ${dayShort(p.date)}`
        },
        label: (ctx: { dataset: { label?: string }; raw: unknown }) =>
          `${ctx.dataset.label}: ${ctx.raw === null || ctx.raw === undefined ? 'tidak tercatat' : ctx.raw + ' porsi'}`,
        afterBody: (items: { dataIndex: number }[]) => {
          const p = props.series[items[0].dataIndex]
          const out = [`Diproduksi: ${p.produced === null ? 'tidak tercatat' : p.produced + ' porsi'}`]
          if (p.stockout_menus) out.push(`${p.stockout_menus} menu stok habis`)
          return out
        },
      },
    },
  },
  scales: {
    x: { stacked: true, grid: { display: false }, border: { display: false }, ticks: { maxRotation: 0, autoSkipPadding: 14, color: css('--muted'), font: { family: css('--font'), size: 11 } } },
    y: {
      stacked: true, beginAtZero: true, border: { display: false },
      grid: { color: css('--line') }, ticks: { color: css('--muted'), font: { family: css('--font'), size: 11 }, maxTicksLimit: 6 },
    },
  },
}))
</script>

<template>
  <div class="chart"><Bar :data="(data as never)" :options="(options as never)" :plugins="[stockoutPlugin as never]" /></div>
</template>

<style scoped>
.chart { height: 300px; position: relative; }
@media (max-width: 520px) { .chart { height: 240px; } }
</style>
