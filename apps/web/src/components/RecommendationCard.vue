<script setup lang="ts">
import { computed, ref, watch } from "vue";
import {
  Check,
  PencilLine,
  AlertTriangle,
  RotateCcw,
  LineChart,
  Sparkles,
  TrendingUp,
  TrendingDown,
  PackageX,
  Info,
  CalendarX,
} from "lucide-vue-next";
import StepperField from "./StepperField.vue";
import Modal from "./Modal.vue";
import type { Recommendation } from "../api/types";
import { api, ApiError, errMsg } from "../api/client";
import { dayShort, num, METHOD_LABEL } from "../lib/format";
import { toast } from "../lib/toast";

const props = defineProps<{ item: Recommendation }>();
const emit = defineEmits<{ updated: [Recommendation]; backtest: [string] }>();

const qty = ref<number | null>(
  props.item.final_quantity ?? props.item.recommended,
);
const reason = ref(props.item.override_reason || "");
const fields = ref<Record<string, string>>({});
const busy = ref(false);
const showDetail = ref(false);
watch(
  () => props.item,
  (it) => {
    qty.value = it.final_quantity ?? it.recommended;
    reason.value = it.override_reason || "";
  },
);

const r = computed(() => props.item.rationale);
const decided = computed(() => props.item.final_quantity !== null);
const cold = computed(() => props.item.method === "cold_start");
const changed = computed(() => qty.value !== props.item.recommended);
const maxV = computed(() =>
  Math.max(
    1,
    props.item.recommended ?? 0,
    ...r.value.values_used.map((v) => v.sold),
  ),
);
const delta = computed(() =>
  qty.value !== null && props.item.recommended !== null
    ? qty.value - props.item.recommended
    : 0,
);
const initials = computed(() =>
  props.item.menu_name
    .split(/\s+/)
    .map((w) => w[0])
    .slice(0, 2)
    .join("")
    .toUpperCase(),
);
const REASONS = [
  "Pesanan katering",
  "Cuaca hujan",
  "Ada acara",
  "Hari libur",
  "Bahan terbatas",
];

/** Posisi rekomendasi pada rentang min–maks data yang dipakai (0–100%). */
const range = computed(() => {
  const { min, max } = r.value;
  const rec = props.item.recommended;
  if (min === null || max === null || rec === null) return null;
  const lo = Math.min(min, rec);
  const hi = Math.max(max, rec);
  const span = hi - lo || 1;
  return {
    min,
    max,
    lo,
    hi,
    from: ((min - lo) / span) * 100,
    to: ((max - lo) / span) * 100,
    at: ((rec - lo) / span) * 100,
  };
});

function pickReason(t: string) {
  reason.value = reason.value === t ? "" : t;
}
function useRecommended() {
  qty.value = props.item.recommended;
  reason.value = "";
  decide();
}

async function decide() {
  fields.value = {};
  busy.value = true;
  try {
    const res = await api.post<Recommendation>(
      `/api/v1/recommendations/${props.item.id}/override`,
      { quantity: qty.value, reason: reason.value },
    );
    emit("updated", res);
    toast(
      res.overridden
        ? `Rencana ${res.menu_name} disimpan (diubah)`
        : `Rekomendasi ${res.menu_name} disetujui`,
    );
  } catch (e) {
    if (e instanceof ApiError && Object.keys(e.fields).length)
      fields.value = e.fields;
    else toast(errMsg(e), "error");
  } finally {
    busy.value = false;
  }
}

async function reset() {
  busy.value = true;
  try {
    await api.post(`/api/v1/recommendations/${props.item.id}/reset`);
    emit("updated", {
      ...props.item,
      final_quantity: null,
      overridden: false,
      override_reason: null,
      decided_at: null,
    });
  } catch (e) {
    toast(errMsg(e), "error");
  } finally {
    busy.value = false;
  }
}
</script>

<template>
  <article class="rc card" :class="{ decided, cold }">
    <header class="rc-head">
      <span class="av">{{ initials }}</span>
      <div class="hd">
        <h3>{{ item.menu_name }}</h3>
        <small
          >{{ METHOD_LABEL[item.method] || item.method }} ·
          {{ r.observations_used || r.valid_days }} hari data</small
        >
      </div>
      <span v-if="decided" class="badge green"
        ><Check :size="12" />
        {{ item.overridden ? "Diubah" : "Dikonfirmasi" }}</span
      >
      <span v-else-if="cold" class="badge orange">Isi manual</span>
      <span v-else class="badge amber">Menunggu</span>
    </header>

    <!-- Rekomendasi -->
    <section class="rec">
      <div class="rec-top">
        <span class="eyebrow accent"
          ><Sparkles :size="14" /> Rekomendasi sistem</span
        >
        <span v-if="!cold" class="badge green"
          ><Check :size="12" /> {{ r.valid_days }} hari data</span
        >
      </div>
      <div class="rec-num">
        <b class="num">{{ cold ? "—" : item.recommended }}</b
        ><span>porsi</span>
      </div>
      <p v-if="cold" class="muted small">{{ r.summary }}</p>
      <div v-if="range" class="range">
        <div class="range-l">
          <small>Rentang data dipakai</small
          ><b class="num">{{ range.min }} – {{ range.max }} porsi</b>
        </div>
        <div class="range-track">
          <div
            class="range-band"
            :style="{
              left: range.from + '%',
              width: range.to - range.from + '%',
            }"
          />
          <div class="range-mark" :style="{ left: range.at + '%' }" />
        </div>
      </div>

      <div v-if="!cold && r.values_used.length" class="hist">
        <small class="hist-t"
          >Terjual {{ r.values_used.length }}
          {{ r.weekday || "hari" }} terakhir</small
        >
        <div class="bars">
          <div
            v-for="v in [...r.values_used].reverse()"
            :key="v.date"
            class="bar-col"
            :title="`${dayShort(v.date)}: ${v.sold} porsi${v.stockout ? ' (stok habis)' : ''}`"
          >
            <b class="bv num">{{ v.sold }}</b>
            <div
              class="bar"
              :class="{ so: v.stockout }"
              :style="{ height: Math.max(6, (v.sold / maxV) * 100) + '%' }"
            />
            <span>{{ dayShort(v.date) }}</span>
          </div>
          <div class="bar-col next">
            <b class="bv num">{{ item.recommended }}</b>
            <div
              class="bar rec-bar"
              :style="{
                height:
                  Math.max(6, ((item.recommended ?? 0) / maxV) * 100) + '%',
              }"
            />
            <span>{{ dayShort(item.target_date) }}</span>
          </div>
        </div>
        <div class="hist-legend">
          <span><i style="background: var(--brand)" />Terjual</span>
          <span><i style="background: var(--c-stockout)" />Habis terjual</span>
          <span><i class="dash" />Rekomendasi</span>
        </div>
      </div>
    </section>

    <button class="why" type="button" @click="showDetail = true">
      <Info :size="15" />
      {{ cold ? "Detail & aturan perhitungan" : `Kenapa ${item.recommended} porsi? · Detail aturan` }}
    </button>

    <Modal
      v-if="showDetail"
      :title="`${item.menu_name} · ${item.recommended ?? '—'} porsi`"
      :subtitle="cold ? 'Belum cukup data historis' : `Kenapa ${item.recommended} porsi?`"
      @close="showDetail = false"
    >
      <div class="stack">
        <section v-if="!cold" class="why-list">
          <div class="why-row">
            <span class="icon-box t-green"><TrendingUp :size="16" /></span>
            <div>
              <b>{{
                r.trend_applied && r.base_estimate != null
                  ? `Biasanya ${r.method === "statistical_weekday_median" ? r.weekday + " laku" : "laku"} ${Math.round(r.base_estimate)} porsi`
                  : r.summary
              }}</b>
              <small>Dihitung dari hari yang sama agar pola mingguan terbaca.</small>
            </div>
          </div>
          <div v-if="r.trend_percent != null" class="why-row">
            <span
              class="icon-box"
              :class="
                !r.trend_applied
                  ? 't-blue'
                  : r.trend_percent < 0
                    ? 't-red'
                    : 't-green'
              "
            >
              <component :is="r.trend_percent < 0 ? TrendingDown : TrendingUp" :size="16" />
            </span>
            <div>
              <b v-if="r.trend_applied">
                Tren {{ r.trend_days?.length }} hari kerja terakhir:
                {{ r.trend_percent < 0 ? "turun" : "naik" }}
                {{ Math.abs(r.trend_percent) }}%
              </b>
              <b v-else>
                Tren {{ r.trend_days?.length }} hari kerja terakhir stabil ({{
                  r.trend_percent > 0 ? "+" : ""
                }}{{ r.trend_percent }}%)
              </b>
              <small v-if="r.trend_applied">
                Rekomendasi ikut {{ r.trend_percent < 0 ? "diturunkan" : "dinaikkan" }} (×{{ num(r.trend_factor, 2) }}) supaya tidak menunggu berminggu-minggu.
              </small>
              <small v-else>
                Perubahan di bawah 15% dianggap naik-turun biasa, jadi tidak dikoreksi.
              </small>
              <div v-if="r.trend_days?.length" class="tdays">
                <span
                  v-for="d in r.trend_days"
                  :key="d.date"
                  :class="{ lo: d.ratio < 0.85, hi: d.ratio > 1.15 }"
                  :title="`Terjual ${d.sold}, biasanya ${Math.round(d.expected)}`"
                >{{ dayShort(d.date) }}: {{ d.sold }}/{{ Math.round(d.expected) }}</span>
              </div>
            </div>
          </div>
          <div v-if="r.closed_days" class="why-row">
            <span class="icon-box t-blue"><CalendarX :size="16" /></span>
            <div>
              <b>{{ r.closed_days }} hari libur tidak dihitung</b>
              <small v-if="r.no_input_days">
                {{ r.no_input_days }} di antaranya tanpa rekap. Isi rekapnya kapan saja agar hari itu dihitung sebagai hari kerja.
              </small>
              <small v-else>Hari yang ditandai tutup.</small>
            </div>
          </div>
          <div v-if="r.stockout_days" class="why-row">
            <span class="icon-box t-purple"><PackageX :size="16" /></span>
            <div>
              <b>{{ r.stockout_days }} hari stok habis</b>
              <small>
                Penjualan di hari itu hanya batas bawah permintaan{{
                  r.excluded_stockout_days ? `, ${r.excluded_stockout_days} hari tidak dipakai` : ""
                }}.
              </small>
            </div>
          </div>
          <div class="why-row">
            <span class="icon-box t-blue"><Info :size="16" /></span>
            <div>
              <b>
                Buffer {{ r.buffer_percent }}%<template v-if="r.buffer_portions"> (+{{ r.buffer_portions }} porsi)</template>
              </b>
              <small>Angka bisa kamu ubah. Data riwayat tidak ikut berubah.</small>
            </div>
          </div>
          <ul v-if="r.warnings.length" class="warns">
            <li v-for="w in r.warnings" :key="w"><AlertTriangle :size="14" /> {{ w }}</li>
          </ul>
        </section>
        <p v-else-if="r.warnings.length" class="warns-p">
          <AlertTriangle :size="14" /> {{ r.warnings[0] }}
        </p>

        <div class="why-body">
          <dl>
            <div>
              <dt>Rumus</dt>
              <dd class="num">{{ r.formula }}</dd>
            </div>
            <div>
              <dt>Hari valid dalam jendela</dt>
              <dd>{{ r.valid_days }} hari ({{ dayShort(r.window_from) }} – {{ dayShort(r.window_to) }})</dd>
            </div>
            <div v-if="!cold">
              <dt>Data dipakai</dt>
              <dd>{{ r.observations_used }} hari · min {{ r.min }} · maks {{ r.max }} · rata-rata {{ num(r.mean, 1) }}</dd>
            </div>
            <div>
              <dt>Buffer</dt>
              <dd>{{ r.buffer_percent }}%<template v-if="r.capacity !== null"> · kapasitas {{ r.capacity }}</template></dd>
            </div>
            <div>
              <dt>Stok habis</dt>
              <dd>{{ r.stockout_days }} hari ({{ r.excluded_stockout_days }} dikeluarkan) · {{ r.unknown_stockout_days }} tidak diketahui</dd>
            </div>
            <div>
              <dt>Hari libur</dt>
              <dd>{{ r.closed_days }} (tidak dihitung){{ r.no_input_days ? ` · ${r.no_input_days} tanpa rekap` : "" }}</dd>
            </div>
            <div v-if="r.trend_factor != null">
              <dt>Faktor tren</dt>
              <dd class="num">×{{ num(r.trend_factor, 2) }}{{ r.trend_applied ? " (dipakai)" : " (tidak dipakai, < 15%)" }}</dd>
            </div>
          </dl>
          <button
            v-if="!cold"
            class="btn btn-ghost btn-sm"
            @click="showDetail = false; emit('backtest', item.menu_id)"
          >
            <LineChart :size="15" /> Uji akurasi mundur
          </button>
        </div>
      </div>
    </Modal>

    <!-- Keputusan -->
    <footer class="decide">
      <template v-if="decided">
        <div class="final">
          <span class="icon-box t-green"><Check :size="18" /></span>
          <div>
            <b class="num">{{ item.final_quantity }} porsi</b>
            {{
              item.overridden
                ? "direncanakan (diubah dari rekomendasi)"
                : "disetujui"
            }}
            <div v-if="item.override_reason" class="muted small">
              Alasan: {{ item.override_reason }}
            </div>
          </div>
        </div>
        <button class="btn btn-ghost btn-sm" :disabled="busy" @click="reset">
          <RotateCcw :size="14" /> Ubah
        </button>
      </template>
      <template v-else>
        <h4>Jumlah yang akan dimasak</h4>
        <StepperField v-model="qty" big :invalid="!!fields.quantity" label="" />
        <p
          v-if="!cold && delta !== 0"
          class="delta"
          :class="delta > 0 ? 'up' : 'down'"
        >
          {{ delta > 0 ? "+" : "" }}{{ delta }} dari rekomendasi
        </p>
        <template v-if="changed || cold">
          <span class="label">{{
            cold ? "Catatan (opsional)" : "Alasan perubahan"
          }}</span>
          <div v-if="!cold" class="chips">
            <button
              v-for="t in REASONS"
              :key="t"
              type="button"
              class="chip"
              :class="{ on: reason === t }"
              @click="pickReason(t)"
            >
              <Check v-if="reason === t" :size="13" /> {{ t }}
            </button>
          </div>
          <input
            v-model="reason"
            class="input"
            :class="{ invalid: fields.reason }"
            :placeholder="cold ? 'Catatan' : 'Alasan perubahan'"
            maxlength="300"
          />
        </template>
        <span v-if="fields.quantity || fields.reason" class="err-text">{{
          fields.quantity || fields.reason
        }}</span>
        <div class="actions">
          <button
            v-if="changed && !cold"
            class="btn btn-ghost"
            :disabled="busy"
            @click="useRecommended"
          >
            Pakai {{ item.recommended }}
          </button>
          <button
            class="btn grow"
            :class="changed || cold ? 'btn-accent' : 'btn-primary'"
            :disabled="busy || qty === null"
            @click="decide"
          >
            <PencilLine v-if="changed || cold" :size="16" /><Check
              v-else
              :size="16"
            />
            {{
              cold
                ? "Simpan rencana"
                : changed
                  ? `Simpan ${qty ?? ""} porsi`
                  : `Setujui ${qty} porsi`
            }}
          </button>
        </div>
      </template>
    </footer>

    <div v-if="item.actual" class="actual">
      <span class="muted small">Realisasi:</span>
      <span
        ><span class="dot" style="background: var(--c-produced)" /> diproduksi
        <b class="num">{{ num(item.actual.produced) }}</b></span
      >
      <span
        ><span class="dot" style="background: var(--c-sold)" /> terjual
        <b class="num">{{ num(item.actual.sold) }}</b></span
      >
      <span
        ><span class="dot" style="background: var(--c-wasted)" /> terbuang
        <b class="num">{{ num(item.actual.wasted) }}</b></span
      >
      <span v-if="item.actual.stockout" class="badge purple">stok habis</span>
    </div>
  </article>
</template>

<style scoped>
.rc {
  display: flex;
  flex-direction: column;
  gap: 16px;
  min-width: 0;
}
.rc.decided {
  border-color: var(--brand-100);
}
.rc-head {
  display: flex;
  gap: 12px;
  align-items: center;
}
.av {
  width: 42px;
  height: 42px;
  border-radius: 12px;
  display: grid;
  place-items: center;
  font-size: 0.82rem;
  font-weight: 800;
  flex: none;
  background: var(--accent-50);
  color: var(--accent-700);
}
.hd {
  flex: 1;
  min-width: 0;
}
.hd h3 {
  font-size: 1.08rem;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.hd small {
  color: var(--muted);
  font-size: 0.78rem;
}
.rec {
  border: 1px solid var(--line);
  border-radius: 18px;
  padding: 16px;
  display: flex;
  flex-direction: column;
  gap: 14px;
}
.rec-top {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 8px;
}
.eyebrow.accent {
  color: var(--accent-700);
}
.eyebrow.accent svg {
  color: var(--accent);
}
.rec-num {
  display: flex;
  align-items: baseline;
  gap: 8px;
}
.rec-num b {
  font-size: 2.6rem;
  font-weight: 800;
  letter-spacing: -0.045em;
  line-height: 1;
}
.cold .rec-num b {
  color: var(--muted);
}
.rec-num span {
  font-weight: 650;
  color: var(--ink-2);
}
.range {
  display: flex;
  flex-direction: column;
  gap: 8px;
}
.range-l {
  display: flex;
  justify-content: space-between;
  font-size: 0.8rem;
}
.range-l small {
  color: var(--muted);
}
.range-track {
  position: relative;
  height: 10px;
  border-radius: 99px;
  background: var(--line);
}
.range-band {
  position: absolute;
  top: 0;
  bottom: 0;
  background: var(--brand-100);
  border-radius: 99px;
}
.range-mark {
  position: absolute;
  top: 50%;
  width: 16px;
  height: 16px;
  border-radius: 50%;
  background: var(--brand);
  border: 3px solid var(--surface);
  transform: translate(-50%, -50%);
  box-shadow: var(--shadow-sm);
}
.hist {
  background: var(--surface-2);
  border-radius: 14px;
  padding: 12px 14px;
  display: flex;
  flex-direction: column;
  gap: 10px;
}
.hist-t {
  font-weight: 700;
  color: var(--ink-2);
  font-size: 0.78rem;
}
.bars {
  display: flex;
  gap: 6px;
  align-items: flex-end;
  height: 110px;
}
.bar-col {
  flex: 1;
  height: 100%;
  display: flex;
  flex-direction: column;
  justify-content: flex-end;
  align-items: center;
  gap: 4px;
  min-width: 0;
}
.bv {
  font-size: 0.72rem;
  color: var(--ink);
}
.bar-col span {
  font-size: 0.66rem;
  color: var(--muted);
  white-space: nowrap;
}
.bar {
  width: 100%;
  max-width: 32px;
  background: var(--brand);
  border-radius: 7px;
}
.bar.so {
  background: var(--c-stockout);
}
.bar.rec-bar {
  background: var(--accent-100);
  border: 1.5px dashed var(--accent);
}
.next .bv,
.next span {
  color: var(--accent-700);
  font-weight: 700;
}
.hist-legend {
  display: flex;
  gap: 14px;
  flex-wrap: wrap;
  font-size: 0.74rem;
  color: var(--ink-2);
}
.hist-legend span {
  display: inline-flex;
  align-items: center;
  gap: 5px;
}
.hist-legend i {
  width: 8px;
  height: 8px;
  border-radius: 50%;
  display: inline-block;
}
.hist-legend i.dash {
  background: var(--accent);
}
.why-list {
  display: flex;
  flex-direction: column;
  gap: 12px;
}
.why-list h4,
.decide h4 {
  font-size: 0.95rem;
}
.why-row {
  display: flex;
  gap: 12px;
  align-items: flex-start;
}
.why-row .icon-box {
  width: 32px;
  height: 32px;
}
.why-row div {
  display: flex;
  flex-direction: column;
  gap: 1px;
}
.why-row b {
  font-size: 0.86rem;
  font-weight: 650;
}
.why-row small {
  font-size: 0.78rem;
  color: var(--muted);
}
.t-green {
  background: var(--brand-50);
  color: var(--brand);
}
.t-purple {
  background: var(--stockout-50);
  color: var(--c-stockout);
}
.t-blue {
  background: var(--info-50);
  color: var(--info);
}
.t-red {
  background: var(--danger-50);
  color: var(--danger);
}
.why-row .tdays {
  flex-direction: row;
  flex-wrap: wrap;
  gap: 6px;
  margin-top: 6px;
}
.tdays span {
  font-size: 0.74rem;
  font-weight: 700;
  padding: 3px 7px;
  border-radius: 7px;
  background: var(--surface-2);
  border: 1px solid var(--line);
  color: var(--ink-2);
}
.tdays span.lo {
  color: var(--danger);
}
.tdays span.hi {
  color: var(--brand);
}
.warns {
  list-style: none;
  margin: 0;
  padding: 10px 12px;
  background: var(--warn-50);
  border-radius: 10px;
  display: grid;
  gap: 4px;
}
.warns li,
.warns-p {
  display: flex;
  gap: 6px;
  font-size: 0.8rem;
  color: #7a520f;
  align-items: flex-start;
}
.warns svg,
.warns-p svg {
  flex: none;
  margin-top: 2px;
}
.why {
  align-self: flex-start;
  display: inline-flex;
  gap: 4px;
  align-items: center;
  border: 0;
  background: none;
  font: inherit;
  font-size: 0.82rem;
  font-weight: 700;
  color: var(--brand);
  cursor: pointer;
  padding: 0;
}
.why svg {
  transition: transform 0.15s;
}
.why svg.rot {
  transform: rotate(180deg);
}
.why-body {
  background: var(--surface-2);
  border: 1px solid var(--line-2);
  border-radius: 12px;
  padding: 12px 14px;
  display: flex;
  flex-direction: column;
  gap: 10px;
  align-items: flex-start;
}
.why-body dl {
  margin: 0;
  display: grid;
  gap: 6px;
  width: 100%;
}
.why-body dl div {
  display: grid;
  grid-template-columns: 170px 1fr;
  gap: 8px;
  font-size: 0.82rem;
}
.why-body dt {
  color: var(--muted);
}
.why-body dd {
  margin: 0;
  font-weight: 600;
}
.decide {
  border-top: 1px solid var(--line-2);
  padding-top: 16px;
  display: flex;
  flex-direction: column;
  gap: 10px;
}
.decided .decide {
  flex-direction: row;
  justify-content: space-between;
  align-items: center;
  flex-wrap: wrap;
}
.delta {
  margin-top: -4px;
  text-align: center;
  font-size: 0.8rem;
  font-weight: 750;
}
.delta.up {
  color: var(--accent-700);
}
.delta.down {
  color: var(--info);
}
.chips {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.chip {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  padding: 7px 12px;
  border-radius: 99px;
  border: 1px solid var(--line-strong);
  background: var(--surface);
  font: inherit;
  font-size: 0.8rem;
  font-weight: 700;
  color: var(--ink-2);
  cursor: pointer;
}
.chip.on {
  background: var(--brand-50);
  border-color: var(--brand);
  color: var(--brand);
}
.actions {
  display: flex;
  gap: 10px;
  margin-top: 4px;
}
.actions .grow {
  flex: 1;
}
.final {
  display: flex;
  gap: 12px;
  align-items: center;
  color: var(--brand-700);
  font-size: 0.9rem;
}
.actual {
  display: flex;
  flex-wrap: wrap;
  gap: 12px;
  align-items: center;
  font-size: 0.85rem;
  background: var(--surface-2);
  padding: 8px 12px;
  border-radius: 10px;
}
.actual > span {
  display: inline-flex;
  align-items: center;
  gap: 5px;
}
@media (max-width: 520px) {
  .why-body dl div {
    grid-template-columns: 1fr;
    gap: 0;
  }
}
</style>
