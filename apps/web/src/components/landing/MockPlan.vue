<script setup lang="ts">
/** Layar contoh "Rencana Produksi" (data ilustrasi). Ukuran memakai em agar ikut lebar bingkai HP. */
const days = [
  { d: 'Rab', n: 25 }, { d: 'Kam', n: 26 }, { d: 'Jum', n: 27, on: true }, { d: 'Sab', n: 28 }, { d: 'Min', n: 29 },
]
const others = [
  { n: 'Es Teh Manis', k: 'Minuman', v: 81, ok: true },
  { n: 'Nasi Goreng', k: 'Makanan', v: 48, ok: false },
]
const bars = [{ v: 41, l: '6 Nov' }, { v: 37, l: '13 Nov' }, { v: 37, l: '20 Nov' }, { v: 39, l: 'Saran', next: true }]
</script>

<template>
  <div class="scr">
    <div class="head">
      <div>
        <b class="t">Rencana Produksi</b>
        <small>4 menu · total 210 porsi</small>
      </div>
      <span class="cal" />
    </div>
    <div class="days">
      <span v-for="x in days" :key="x.n" class="day" :class="{ on: x.on }"><small>{{ x.d }}</small><b>{{ x.n }}</b></span>
    </div>
    <div class="prog">
      <div class="pt"><span>2 dari 4 menu dikonfirmasi</span><b>Sisa 2</b></div>
      <div class="track"><i /></div>
    </div>
    <div class="chips">
      <span class="chip on">Semua <i>4</i></span><span class="chip">Makanan <i>2</i></span><span class="chip">Minuman <i>2</i></span>
    </div>
    <div class="pcard">
      <div class="ch">
        <span class="av">AG</span>
        <div class="cm"><b>Ayam Geprek</b><small>Pola hari yang sama · 45 hari data</small></div>
        <span class="pill">Menunggu</span>
      </div>
      <div class="big"><b>39</b> porsi</div>
      <small class="muted">Terjual 3 Jumat terakhir</small>
      <div class="bars">
        <div v-for="x in bars" :key="x.l" class="bc">
          <small>{{ x.v }}</small>
          <i :class="{ next: x.next }" :style="{ height: x.v * 1.1 + '%' }" />
          <em>{{ x.l }}</em>
        </div>
      </div>
      <div class="acts"><span class="b2">Ubah</span><span class="b1">Setujui 39</span></div>
    </div>
    <div class="others">
      <div v-for="o in others" :key="o.n" class="orow">
        <span class="oav" :class="{ ok: o.ok }">{{ o.ok ? '✓' : o.n.split(' ').map((w) => w[0]).join('').slice(0, 2) }}</span>
        <div class="ot"><b>{{ o.n }}</b><small>{{ o.k }} · {{ o.ok ? 'Disetujui' : 'Menunggu' }}</small></div>
        <span class="ov"><b>{{ o.v }}</b> porsi</span>
      </div>
    </div>
    <nav class="nav">
      <span class="on"><i class="ic" />Rencana</span><span><i class="ic" />Rekap</span><span><i class="ic" />Scan</span><span><i class="ic" />Lainnya</span>
    </nav>
  </div>
</template>

<style scoped>
.scr { height: 100%; display: flex; flex-direction: column; padding: 0.4em 1.1em 0; gap: 0.75em; color: var(--ink); }
.head { display: flex; justify-content: space-between; align-items: flex-start; }
.t { display: block; font-size: 1.55em; font-weight: 800; letter-spacing: -0.03em; line-height: 1.15; }
.head small { color: var(--muted); font-size: 0.85em; }
.cal { width: 2.4em; height: 2.4em; border-radius: 50%; border: 1px solid var(--line); background: #fff; }
.days { display: grid; grid-template-columns: repeat(5, 1fr); gap: 0.4em; }
.day { display: flex; flex-direction: column; align-items: center; padding: 0.45em 0; border-radius: 0.9em; background: #fff; border: 1px solid var(--line); }
.day small { font-size: 0.72em; color: var(--muted); }
.day b { font-size: 1.05em; }
.day.on { background: var(--brand); border-color: var(--brand); color: #fff; }
.day.on small { color: rgba(255, 255, 255, 0.85); }
.prog { background: var(--brand-50); border-radius: 1em; padding: 0.7em 0.8em; }
.pt { display: flex; justify-content: space-between; font-size: 0.8em; color: var(--brand-700); font-weight: 700; margin-bottom: 0.5em; }
.track { height: 0.45em; border-radius: 9px; background: var(--brand-100); overflow: hidden; }
.track i { display: block; width: 50%; height: 100%; background: var(--brand); border-radius: 9px; }
.chips { display: flex; gap: 0.4em; }
.chip { font-size: 0.78em; font-weight: 700; padding: 0.35em 0.75em; border-radius: 99px; background: #fff; border: 1px solid var(--line); color: var(--ink-2); display: inline-flex; gap: 0.35em; align-items: center; }
.chip i { font-style: normal; font-size: 0.9em; background: var(--surface-2); color: var(--muted); padding: 0 0.45em; border-radius: 99px; }
.chip.on { background: var(--brand); color: #fff; border-color: var(--brand); }
.chip.on i { background: rgba(255, 255, 255, 0.22); color: #fff; }
.pcard { background: #fff; border-radius: 1.2em; padding: 0.9em; border: 1px solid var(--line); display: flex; flex-direction: column; gap: 0.35em; box-shadow: 0 8px 20px -14px rgba(0, 0, 0, 0.25); }
.ch { display: flex; align-items: center; gap: 0.6em; }
.av { width: 2.4em; height: 2.4em; border-radius: 0.8em; display: grid; place-items: center; background: var(--accent-50); color: var(--accent-700); font-weight: 800; font-size: 0.85em; }
.cm { flex: 1; min-width: 0; display: flex; flex-direction: column; }
.cm b { font-size: 1.05em; }
.cm small { font-size: 0.72em; color: var(--muted); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.pill { font-size: 0.7em; font-weight: 700; background: var(--warn-50); color: #8f5d0f; padding: 0.25em 0.65em; border-radius: 99px; }
.big { font-size: 0.95em; color: var(--muted); font-weight: 600; margin-top: 0.2em; }
.big b { font-size: 2.6em; color: var(--ink); letter-spacing: -0.04em; margin-right: 0.1em; }
.pcard > small { font-size: 0.75em; }
.bars { display: grid; grid-template-columns: repeat(4, 1fr); gap: 0.7em; height: 6.5em; align-items: end; padding: 0 0.3em; }
.bc { height: 100%; display: flex; flex-direction: column; align-items: center; justify-content: flex-end; gap: 0.2em; }
.bc small { font-size: 0.72em; font-weight: 700; }
.bc i { width: 1.8em; max-height: 72%; background: var(--brand); border-radius: 0.45em 0.45em 0.2em 0.2em; }
.bc i.next { background: var(--accent-100); border: 1.5px dashed var(--accent); }
.bc em { font-style: normal; font-size: 0.62em; color: var(--muted); }
.acts { display: grid; grid-template-columns: 1fr 1.6fr; gap: 0.5em; margin-top: 0.3em; }
.acts span { text-align: center; padding: 0.65em 0; border-radius: 0.8em; font-weight: 700; font-size: 0.85em; }
.b1 { background: var(--brand); color: #fff; }
.b2 { border: 1px solid var(--line-strong); color: var(--ink-2); }
.others { background: #fff; border: 1px solid var(--line); border-radius: 1.2em; padding: 0.3em 0.8em; }
.orow { display: flex; align-items: center; gap: 0.6em; padding: 0.5em 0; }
.orow + .orow { border-top: 1px solid var(--line-2); }
.oav { width: 2.1em; height: 2.1em; border-radius: 0.7em; display: grid; place-items: center; font-weight: 800; font-size: 0.75em; background: var(--accent-50); color: var(--accent-700); flex: none; }
.oav.ok { background: var(--brand-50); color: var(--brand); font-size: 0.95em; }
.ot { flex: 1; min-width: 0; display: flex; flex-direction: column; line-height: 1.25; }
.ot b { font-size: 0.88em; }
.ot small { font-size: 0.7em; color: var(--muted); }
.ov { font-size: 0.72em; color: var(--muted); font-weight: 600; white-space: nowrap; }
.ov b { font-size: 1.35em; color: var(--ink); letter-spacing: -0.02em; }
.nav { margin: auto -1.1em 0; display: grid; grid-template-columns: repeat(4, 1fr); background: #fff; border-top: 1px solid var(--line); padding: 0.55em 0 0.3em; }
.nav span { display: flex; flex-direction: column; align-items: center; gap: 0.2em; font-size: 0.68em; color: var(--muted); font-weight: 600; }
.nav .ic { width: 1.6em; height: 1.6em; border-radius: 0.5em; background: var(--line); }
.nav .on { color: var(--brand); }
.nav .on .ic { background: var(--brand-100); }
</style>
