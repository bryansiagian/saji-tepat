<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref } from "vue";
import {
  ArrowRight,
  FileSpreadsheet,
  ScanLine,
  Sparkles,
  ClipboardCheck,
  LayoutDashboard,
  Layers,
  Trash2,
  PackageX,
  NotebookPen,
  CalendarClock,
  ShieldCheck,
  Leaf,
  ChevronDown,
  Download,
  Smartphone,
  Monitor,
  Menu as MenuIcon,
  X,
  Mail,
  Phone,
} from "lucide-vue-next";
import Logo from "../components/Logo.vue";
import PhoneFrame from "../components/landing/PhoneFrame.vue";
import BrowserFrame from "../components/landing/BrowserFrame.vue";
import LaptopFrame from "../components/landing/LaptopFrame.vue";
import MobileShot from "../components/landing/MobileShot.vue";
import { useAuth } from "../stores/auth";

const auth = useAuth();
const menuOpen = ref(false);

const problems = [
  {
    i: Trash2,
    t: "Produksi berlebih",
    d: "Bahan dan makanan berpotensi terbuang di akhir hari.",
  },
  {
    i: PackageX,
    t: "Produksi kurang",
    d: "Pelanggan kehabisan menu favoritnya.",
  },
  {
    i: NotebookPen,
    t: "Catatan tercecer",
    d: "Penjualan tersebar di buku, Excel, atau sekadar ingatan.",
  },
  {
    i: CalendarClock,
    t: "Tanpa evaluasi",
    d: "Rencana besok dibuat tanpa melihat hasil hari-hari sebelumnya.",
  },
];

const features = [
  {
    i: Sparkles,
    t: "Rekomendasi porsi transparan",
    d: "Estimasi dari pola hari yang sama + tren terbaru, lengkap dengan alasan dan data yang dipakai. Bukan kotak hitam.",
    tone: "g",
  },
  {
    i: ScanLine,
    t: "Smart Ledger Scan",
    d: "Foto halaman buku catatan, AI membaca tulisannya, kamu periksa sebelum disimpan.",
    tone: "o",
  },
  {
    i: FileSpreadsheet,
    t: "Impor CSV & isi manual",
    d: "Pindahkan riwayat 30–60 hari dari Excel atau isi tabel. Kolom dipetakan otomatis.",
    tone: "b",
  },
  {
    i: ClipboardCheck,
    t: "Rekap harian yang jujur",
    d: "Diproduksi, terjual, terbuang, dan stok habis dicatat terpisah. Sisa tidak disamakan dengan sampah.",
    tone: "g",
  },
  {
    i: LayoutDashboard,
    t: "Dashboard evaluasi",
    d: "Bandingkan rencana dengan hasil nyata, lihat pola per menu, dan estimasi nilai bahan yang terbuang.",
    tone: "p",
  },
  {
    i: Layers,
    t: "Kategori menu",
    d: "Kelompokkan Makanan, Minuman, Camilan, lalu saring rencana produksi per kategori.",
    tone: "o",
  },
];

const steps = [
  {
    t: "Daftarkan usaha",
    d: "Buat akun dengan email aktif dan verifikasi kode OTP.",
  },
  {
    t: "Masukkan menu & riwayat",
    d: "Tambah menu, lalu impor CSV, isi manual, atau scan buku catatan.",
  },
  {
    t: "Terima rencana harian",
    d: "Setujui rekomendasi atau ubah dengan alasan, sesuai kondisimu.",
  },
  {
    t: "Catat & evaluasi",
    d: "Rekap hasil setiap hari; rekomendasi makin pas seiring data bertambah.",
  },
];

const screens = [
  {
    key: "scan",
    label: "Scan Buku",
    d: "Arahkan kamera ke buku catatan. Hasil bacaan AI selalu ditinjau dulu: baris yang meragukan ditandai untuk dicek.",
    src: "/demo/scan_menu.png",
    scan: true,
  },
  {
    key: "plan",
    label: "Rencana Produksi",
    d: "Pilih tanggal, lihat saran porsi tiap menu beserta riwayat penjualan di hari yang sama, lalu setujui sekali ketuk.",
    src: "/demo/rencana_produksi_1.png",
    scan: false,
  },
  {
    key: "home",
    label: "Beranda & Ringkasan",
    d: "Lihat target porsi hari ini, ringkasan rekap terakhir, dan grafik performa 7 hari terakhir dalam satu layar.",
    src: "/demo/beranda.png",
    scan: false,
  },
];
const active = ref("scan");
const current = computed(() => screens.find((s) => s.key === active.value)!);

const faqs = [
  {
    q: "Apakah pelanggan saya perlu memakai aplikasi ini?",
    a: "Tidak. SajiTepat hanya untuk penjual/pengelola usaha. Tidak ada pemesanan, pembayaran, atau akun pelanggan. Kamu cukup mencatat total harian.",
  },
  {
    q: "Bagaimana jika saya belum punya data penjualan?",
    a: "Bisa mulai tanpa histori. Rencanakan manual dulu; rekomendasi otomatis muncul setelah sekitar 7 hari data terkumpul.",
  },
  {
    q: "Seberapa akurat rekomendasinya?",
    a: "Rekomendasi adalah estimasi statistik, bukan jaminan. Setiap saran menampilkan alasan dan data yang dipakai, dan ada fitur uji mundur untuk membandingkan akurasinya dengan cara sederhana.",
  },
  {
    q: "Apakah data toko saya aman?",
    a: "Data setiap toko terpisah dan hanya bisa diakses pemiliknya. Kata sandi disimpan ter-hash, dan foto buku catatan tidak dipublikasikan serta dihapus otomatis setelah beberapa hari.",
  },
  {
    q: "Aplikasinya tersedia di mana?",
    a: "Aplikasi Android untuk pemakaian harian (termasuk scan buku) dan aplikasi web untuk dashboard serta pengelolaan data di laptop.",
  },
];
const openFaq = ref<number | null>(0);

// Animasi muncul saat di-scroll (dimatikan bila pengguna memilih reduced motion).
let io: IntersectionObserver | null = null;
onMounted(() => {
  document.title = "SajiTepat · Rencanakan porsi dengan data";
  const els = document.querySelectorAll<HTMLElement>("[data-reveal]");
  if (
    window.matchMedia("(prefers-reduced-motion: reduce)").matches ||
    !("IntersectionObserver" in window)
  ) {
    els.forEach((el) => el.classList.add("shown"));
    return;
  }
  io = new IntersectionObserver(
    (entries) => {
      for (const e of entries)
        if (e.isIntersecting) {
          e.target.classList.add("shown");
          io?.unobserve(e.target);
        }
    },
    { threshold: 0.12 },
  );
  els.forEach((el) => io!.observe(el));
});
onBeforeUnmount(() => io?.disconnect());

// Label di bawah HP 3D (ponsel): berganti menunjukkan alur scan → impor → kategori → rekomendasi.
const flow = [
  { i: ScanLine, t: "AI membaca buku catatan" },
  { i: FileSpreadsheet, t: "Mengimpor data penjualan" },
  { i: Layers, t: "Mengelompokkan menu otomatis" },
  { i: Sparkles, t: "Merekomendasikan porsi besok" },
];
const flowIdx = ref(0);
const flowNow = computed(() => flow[flowIdx.value]);

const frontShots = [
  { kind: "scan" as const, src: "/demo/scan_menu.png", alt: "Scan buku catatan" },
  { kind: "img" as const, src: "/demo/beranda.png", alt: "Beranda SajiTepat" },
];
const backShots = [
  { src: "/demo/rencana_produksi_1.png", alt: "Rencana Produksi — saran porsi" },
  { src: "/demo/rencana_produksi_2.png", alt: "Rencana Produksi — semua dikonfirmasi" },
];
const shotIdx = ref(0);
const frontShot = computed(() => frontShots[shotIdx.value % frontShots.length]);
const backShot = computed(() => backShots[shotIdx.value % backShots.length]);

let flowTimer: ReturnType<typeof setInterval> | undefined;
let shotTimer: ReturnType<typeof setInterval> | undefined;

const navItems = [
  { id: "fitur", label: "Fitur" },
  { id: "cara-kerja", label: "Cara kerja" },
  { id: "tampilan", label: "Tampilan" },
  { id: "faq", label: "FAQ" },
];
const activeSection = ref("");

function updateActiveSection() {
  const scrollBottom = window.innerHeight + window.scrollY;
  const docHeight = document.documentElement.scrollHeight;
  if (scrollBottom >= docHeight - 24) {
    activeSection.value = "faq";
    return;
  }
  let currentId = "";
  for (const item of navItems) {
    const el = document.getElementById(item.id);
    if (!el) continue;
    if (el.getBoundingClientRect().top <= 160) {
      currentId = item.id;
    }
  }
  activeSection.value = currentId;
}

onMounted(() => {
  flowTimer = setInterval(
    () => (flowIdx.value = (flowIdx.value + 1) % flow.length),
    2400,
  );
  shotTimer = setInterval(
    () => (shotIdx.value = (shotIdx.value + 1) % 2),
    7000,
  );
  updateActiveSection();
  window.addEventListener("scroll", updateActiveSection, { passive: true });
  window.addEventListener("resize", updateActiveSection, { passive: true });
});
onBeforeUnmount(() => {
  clearInterval(flowTimer);
  clearInterval(shotTimer);
  window.removeEventListener("scroll", updateActiveSection);
  window.removeEventListener("resize", updateActiveSection);
});

function go(id: string) {
  menuOpen.value = false;
  activeSection.value = id;
  document
    .getElementById(id)
    ?.scrollIntoView({ behavior: "smooth", block: "start" });
}
</script>

<template>
  <div class="landing">
    <!-- ================= NAV ================= -->
    <header class="nav">
      <div class="wrap nav-in">
        <RouterLink to="/" class="home-link" aria-label="SajiTepat"
          ><Logo :size="34" animated /></RouterLink>
        <nav class="links" :class="{ open: menuOpen }">
          <a
            v-for="item in navItems"
            :key="item.id"
            :href="'#' + item.id"
            :class="{ active: activeSection === item.id }"
            :aria-current="activeSection === item.id ? 'location' : undefined"
            @click.prevent="go(item.id)"
            >{{ item.label }}</a
          >
          <div class="nav-cta-mobile">
            <template v-if="auth.isLoggedIn"
              ><RouterLink to="/dashboard" class="btn btn-primary btn-block"
                >Buka dashboard</RouterLink
              ></template
            >
            <template v-else>
              <RouterLink to="/masuk" class="btn btn-ghost btn-block"
                >Masuk</RouterLink
              >
              <RouterLink to="/daftar" class="btn btn-primary btn-block"
                >Daftar gratis</RouterLink
              >
            </template>
          </div>
        </nav>
        <div class="nav-cta">
          <template v-if="auth.isLoggedIn"
            ><RouterLink to="/dashboard" class="btn btn-primary"
              >Buka dashboard <ArrowRight :size="16" /></RouterLink
          ></template>
          <template v-else>
            <RouterLink to="/masuk" class="btn btn-ghost">Masuk</RouterLink>
            <RouterLink to="/daftar" class="btn btn-primary"
              >Daftar gratis</RouterLink
            >
          </template>
        </div>
        <button
          class="burger"
          :aria-expanded="menuOpen"
          aria-label="Menu navigasi"
          @click="menuOpen = !menuOpen"
        >
          <X v-if="menuOpen" :size="22" /><MenuIcon v-else :size="22" />
        </button>
      </div>
    </header>

    <!-- ================= HERO ================= -->
    <section class="hero">
      <div class="blob b1" aria-hidden="true" />
      <div class="blob b2" aria-hidden="true" />
      <div class="wrap hero-in">
        <div class="hero-copy">
          <span class="kicker"
            ><Leaf :size="14" /> Untuk kantin & katering kecil · SDG 12</span
          >
          <h1>Masak secukupnya,<br /><span class="hl">laku semuanya.</span></h1>
          <p class="lead">
            SajiTepat membantu kamu memperkirakan berapa porsi yang perlu
            dimasak setiap hari dari catatan penjualanmu sendiri, supaya makanan
            tidak terbuang dan pelanggan tidak kehabisan.
          </p>
          <div class="hero-cta">
            <RouterLink
              :to="auth.isLoggedIn ? '/dashboard' : '/daftar'"
              class="btn btn-primary btn-lg"
              >{{ auth.isLoggedIn ? "Buka dashboard" : "Mulai gratis" }}
              <ArrowRight :size="18"
            /></RouterLink>
            <a
              href="#tampilan"
              class="btn btn-ghost btn-lg"
              @click.prevent="go('tampilan')"
              >Lihat tampilan</a
            >
          </div>
          <div class="hero-dl">
            <a class="dl-badge" href="/downloads/SajiTepat-v1.0.0.apk" download="SajiTepat-v1.0.0.apk" aria-label="Download Aplikasi Android">
              <span class="dl-ico" aria-hidden="true">
                <svg viewBox="0 0 24 24" width="22" height="22" fill="currentColor">
                  <path d="M17.523 15.341a1 1 0 1 1 0-2 1 1 0 0 1 0 2m-11.046 0a1 1 0 1 1 0-2 1 1 0 0 1 0 2m11.405-6.02 1.997-3.46a.416.416 0 0 0-.152-.567.416.416 0 0 0-.568.152l-2.022 3.504A11.86 11.86 0 0 0 12 7.826c-1.833 0-3.562.404-5.137 1.124L4.841 5.446a.416.416 0 0 0-.568-.152.416.416 0 0 0-.152.567l1.997 3.46C2.688 11.186.343 14.659 0 18.76h24c-.344-4.101-2.688-7.574-6.118-9.439" />
                </svg>
              </span>
              <span class="dl-txt">
                <small>Versi Android</small>
                <b>Download Aplikasi</b>
              </span>
              <span class="dl-act" aria-hidden="true"><Download :size="17" /></span>
            </a>
          </div>
          <ul class="ticks">
            <li><ShieldCheck :size="16" /> Data tiap toko terpisah</li>
            <li><Smartphone :size="16" /> Android</li>
            <li><Monitor :size="16" /> Web</li>
          </ul>
        </div>
        <div class="hero-art">
          <div class="ph-back">
            <PhoneFrame :width="250" raw>
              <Transition name="shot" mode="out-in">
                <MobileShot :key="backShot.src" :src="backShot.src" :alt="backShot.alt" />
              </Transition>
            </PhoneFrame>
          </div>
          <div class="ph-front">
            <PhoneFrame :width="290" raw>
              <Transition name="shot" mode="out-in">
                <MobileShot
                  :key="frontShot.src"
                  :src="frontShot.src"
                  :alt="frontShot.alt"
                  :scan="frontShot.kind === 'scan'"
                />
              </Transition>
            </PhoneFrame>
          </div>
          <div class="float f1">
            <b>39</b> porsi disarankan<small>dari 45 hari data</small>
          </div>
          <div class="float f3" aria-live="polite">
            <Transition name="msg" mode="out-in">
              <span :key="flowIdx" class="msg"
                ><component :is="flowNow.i" :size="16" /> {{ flowNow.t }}</span
              >
            </Transition>
            <span class="steps-dots" aria-hidden="true"
              ><i
                v-for="(_, k) in flow"
                :key="k"
                :class="{ on: k === flowIdx }"
            /></span>
          </div>
        </div>
      </div>
    </section>

    <!-- ================= MASALAH ================= -->
    <section class="sec">
      <div class="wrap">
        <div class="sec-head" data-reveal>
          <span class="eyebrow-l">Masalah sehari-hari</span>
          <h2>Menebak jumlah porsi itu mahal</h2>
          <p>
            Kelebihan berarti bahan terbuang; kekurangan berarti penjualan
            hilang. Keduanya terjadi karena rencana dibuat tanpa data.
          </p>
        </div>
        <div class="probs">
          <div
            v-for="(p, i) in problems"
            :key="p.t"
            class="prob"
            data-reveal
            :style="{ transitionDelay: i * 70 + 'ms' }"
          >
            <span class="pi"><component :is="p.i" :size="20" /></span>
            <b>{{ p.t }}</b>
            <p>{{ p.d }}</p>
          </div>
        </div>
      </div>
    </section>

    <!-- ================= FITUR ================= -->
    <section id="fitur" class="sec alt">
      <div class="wrap">
        <div class="sec-head" data-reveal>
          <span class="eyebrow-l">Fitur</span>
          <h2>Dari buku catatan ke rencana produksi</h2>
          <p>
            Semua yang dibutuhkan penjual untuk beralih dari perkiraan ke data,
            tanpa harus paham statistik.
          </p>
        </div>
        <div class="feats">
          <article
            v-for="(f, i) in features"
            :key="f.t"
            class="feat"
            :class="f.tone"
            data-reveal
            :style="{ transitionDelay: (i % 3) * 80 + 'ms' }"
          >
            <span class="fi"><component :is="f.i" :size="22" /></span>
            <h3>{{ f.t }}</h3>
            <p>{{ f.d }}</p>
          </article>
        </div>
      </div>
    </section>

    <!-- ================= CARA KERJA ================= -->
    <section id="cara-kerja" class="sec">
      <div class="wrap">
        <div class="sec-head" data-reveal>
          <span class="eyebrow-l">Cara kerja</span>
          <h2>Empat langkah, lalu jadi kebiasaan harian</h2>
        </div>
        <ol class="steps">
          <li
            v-for="(s, i) in steps"
            :key="s.t"
            data-reveal
            :style="{ transitionDelay: i * 90 + 'ms' }"
          >
            <span class="sn">{{ i + 1 }}</span>
            <b>{{ s.t }}</b>
            <p>{{ s.d }}</p>
          </li>
        </ol>
      </div>
    </section>

    <!-- ================= TAMPILAN MOBILE ================= -->
    <section id="tampilan" class="sec dark">
      <div class="wrap show">
        <div class="show-copy" data-reveal>
          <span class="eyebrow-l light"
            ><Smartphone :size="14" /> Aplikasi Android</span
          >
          <h2>Dipakai di dapur, langsung dari ponsel</h2>
          <p class="sub">
            Dirancang untuk layar ponsel: tombol besar, angka jelas, dan bisa
            dipakai sambil bekerja.
          </p>
          <div class="tabs" role="tablist" aria-label="Pilih layar">
            <button
              v-for="s in screens"
              :key="s.key"
              role="tab"
              class="tab"
              :class="{ on: active === s.key }"
              :aria-selected="active === s.key"
              @click="active = s.key"
            >
              <b>{{ s.label }}</b>
              <span>{{ s.d }}</span>
            </button>
          </div>
        </div>
        <div class="show-art" data-reveal>
          <div class="glow" aria-hidden="true" />
          <Transition name="swap" mode="out-in">
            <PhoneFrame :key="active" :width="300" raw
              ><MobileShot
                :src="current.src"
                :alt="current.label"
                :scan="current.scan"
            /></PhoneFrame>
          </Transition>
        </div>
      </div>
    </section>

    <!-- ================= DASHBOARD WEB ================= -->
    <section class="sec">
      <div class="wrap">
        <div class="sec-head" data-reveal>
          <span class="eyebrow-l"><Monitor :size="14" /> Dashboard web</span>
          <h2>Evaluasi lengkap di layar besar</h2>
          <p>
            Kelola menu, impor riwayat, dan lihat perbandingan produksi,
            penjualan, serta makanan terbuang dari laptop.
          </p>
        </div>
        <div class="dash-art" data-reveal>
          <LaptopFrame :ratio="1.63">
            <BrowserFrame url="sajitepat.web.id/dashboard"
              ><img
                class="web-shot"
                src="/demo/dashboard_web.png"
                alt="Dashboard web SajiTepat"
            /></BrowserFrame>
          </LaptopFrame>
          <div class="side-phone">
            <PhoneFrame :width="190" raw
              ><MobileShot src="/demo/beranda.png" alt="Dashboard mobile SajiTepat"
            /></PhoneFrame>
          </div>
        </div>
      </div>
    </section>

    <!-- ================= SDG ================= -->
    <section class="sec alt">
      <div class="wrap sdg" data-reveal>
        <div class="sdg-badge">
          <b>12</b><span>Konsumsi & Produksi yang Bertanggung Jawab</span>
        </div>
        <div>
          <h2>Mendukung SDG 12</h2>
          <p>
            SajiTepat memisahkan makanan <b>tidak terjual</b> dari makanan yang
            <b>benar-benar dibuang</b>, sehingga laporan tidak menyesatkan dan
            pengurangan food waste bisa diukur dengan jujur.
          </p>
          <p class="muted small">
            Status: MVP sudah dibangun dan lolos tes otomatis; dampaknya
            terhadap pengurangan waste belum diukur di lapangan.
          </p>
        </div>
      </div>
    </section>

    <!-- ================= FAQ ================= -->
    <section id="faq" class="sec">
      <div class="wrap faq-wrap">
        <div class="sec-head left" data-reveal>
          <span class="eyebrow-l">FAQ</span>
          <h2>Pertanyaan yang sering muncul</h2>
        </div>
        <div class="faqs">
          <div
            v-for="(f, i) in faqs"
            :key="f.q"
            class="faq"
            :class="{ open: openFaq === i }"
          >
            <button
              :aria-expanded="openFaq === i"
              @click="openFaq = openFaq === i ? null : i"
            >
              {{ f.q }} <ChevronDown :size="18" />
            </button>
            <div v-show="openFaq === i" class="ans">{{ f.a }}</div>
          </div>
        </div>
      </div>
    </section>

    <!-- ================= CTA ================= -->
    <section class="cta">
      <div class="wrap cta-in" data-reveal>
        <span class="cta-logo"><Logo mark animated :size="56" /></span>
        <h2>Rencanakan porsi dengan data, bukan sekadar perkiraan.</h2>
        <p>Gratis untuk dicoba. Cukup email aktif untuk mendaftar.</p>
        <div class="hero-cta center">
          <RouterLink
            :to="auth.isLoggedIn ? '/dashboard' : '/daftar'"
            class="btn btn-accent btn-lg"
            >{{ auth.isLoggedIn ? "Buka dashboard" : "Daftarkan usahamu" }}
            <ArrowRight :size="18"
          /></RouterLink>
          <RouterLink
            v-if="!auth.isLoggedIn"
            to="/masuk"
            class="btn btn-outline-light btn-lg"
            >Sudah punya akun</RouterLink
          >
        </div>
      </div>
    </section>

    <footer class="foot">
      <div class="wrap foot-in">
        <div class="foot-top">
          <Logo :size="28" />
          <div class="foot-contact">
            <a class="foot-link" href="mailto:sajitepat@gmail.com">
              <Mail :size="15" /> sajitepat@gmail.com
            </a>
            <a class="foot-link" href="tel:+62881080811110">
              <Phone :size="15" /> +62881080811110
            </a>
          </div>
        </div>
        <div class="foot-bottom muted small">
          © 2026 SajiTepat · Opsionalll. Dilindungi hak cipta.
        </div>
      </div>
    </footer>
  </div>
</template>

<style scoped>
.landing {
  background: #fffdf9;
  color: var(--ink);
  overflow-x: clip;
}
/* Browser lama tanpa dukungan overflow: clip → potong dekorasi di tiap section agar halaman tidak melebar. */
@supports not (overflow: clip) {
  .hero,
  .sec,
  .cta {
    overflow-x: hidden;
  }
}
.wrap {
  max-width: 1180px;
  margin: 0 auto;
  padding: 0 24px;
}

/* ---------- nav ---------- */
.nav {
  position: sticky;
  top: 0;
  z-index: 30;
  background: rgba(255, 253, 249, 0.85);
  backdrop-filter: saturate(1.4) blur(12px);
  border-bottom: 1px solid rgba(236, 230, 219, 0.7);
}
.nav-in {
  display: flex;
  align-items: center;
  gap: 28px;
  height: 68px;
}
.home-link:hover {
  text-decoration: none;
}
.links {
  display: flex;
  gap: 6px;
  margin-left: 12px;
}
.links a {
  color: var(--ink-2);
  font-weight: 600;
  font-size: 0.93rem;
  padding: 8px 14px;
  border-radius: 10px;
  transition:
    color 0.18s ease,
    background-color 0.18s ease;
}
.links a:hover {
  color: var(--brand);
  background: rgba(30, 122, 78, 0.06);
  text-decoration: none;
}
.links a.active {
  color: var(--brand-700);
  background: var(--brand-50);
  font-weight: 700;
}
#fitur,
#cara-kerja,
#tampilan,
#faq {
  scroll-margin-top: 68px;
}
.nav-cta {
  margin-left: auto;
  display: flex;
  gap: 8px;
}
.nav-cta-mobile,
.burger {
  display: none;
}
.burger {
  margin-left: auto;
  border: 1px solid var(--line);
  background: #fff;
  border-radius: 12px;
  width: 42px;
  height: 42px;
  place-items: center;
  color: var(--ink);
  cursor: pointer;
}

/* ---------- tombol tambahan ---------- */
.btn-lg {
  height: 52px;
  padding: 0 24px;
  font-size: 1rem;
  border-radius: 14px;
}
.btn-accent {
  background: var(--accent);
  color: #fff;
  border: 0;
}
.btn-accent:hover {
  background: var(--accent-700);
  text-decoration: none;
}
.btn-outline-light {
  background: transparent;
  color: #fff;
  border: 1.5px solid rgba(255, 255, 255, 0.45);
}
.btn-outline-light:hover {
  border-color: #fff;
  text-decoration: none;
}

/* ---------- hero ---------- */
.hero {
  position: relative;
  padding: 64px 0 90px;
}
.blob {
  position: absolute;
  border-radius: 50%;
  filter: blur(2px);
  z-index: 0;
}
.b1 {
  width: 520px;
  height: 520px;
  right: -140px;
  top: -120px;
  background: radial-gradient(
    circle,
    var(--brand-50) 0%,
    rgba(234, 244, 238, 0) 70%
  );
}
.b2 {
  width: 380px;
  height: 380px;
  left: -160px;
  bottom: -80px;
  background: radial-gradient(
    circle,
    var(--accent-50) 0%,
    rgba(253, 241, 232, 0) 70%
  );
}
.hero-in {
  position: relative;
  z-index: 1;
  display: grid;
  grid-template-columns: 1.05fr 1fr;
  gap: 40px;
  align-items: center;
}
.kicker {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 6px 12px;
  border-radius: 99px;
  background: var(--brand-50);
  color: var(--brand-700);
  font-weight: 700;
  font-size: 0.82rem;
}
.hero h1 {
  font-size: clamp(2.4rem, 5vw, 3.9rem);
  line-height: 1.05;
  letter-spacing: -0.045em;
  margin: 18px 0 18px;
}
.hl {
  color: var(--brand);
  position: relative;
}
.hl::after {
  content: "";
  position: absolute;
  left: 0;
  right: 0;
  bottom: 0.06em;
  height: 0.18em;
  background: var(--accent-100);
  z-index: -1;
  border-radius: 4px;
}
.lead {
  font-size: 1.12rem;
  color: var(--ink-2);
  max-width: 540px;
  line-height: 1.6;
}
.hero-cta {
  display: flex;
  gap: 12px;
  flex-wrap: wrap;
  margin-top: 28px;
}
.hero-cta.center {
  justify-content: center;
}
.hero-dl {
  margin-top: 14px;
  display: flex;
}
.dl-badge {
  display: inline-flex;
  align-items: center;
  gap: 12px;
  padding: 10px 16px 10px 13px;
  border-radius: 14px;
  background: var(--ink);
  color: #fff;
  border: 1px solid rgba(255, 255, 255, 0.08);
  box-shadow: var(--shadow);
  text-decoration: none;
  cursor: pointer;
  transition: transform 0.16s ease, box-shadow 0.16s ease, background 0.16s ease;
}
.dl-badge:hover {
  transform: translateY(-1px);
  background: #27372d;
}
.dl-badge:active {
  transform: translateY(0);
}
.dl-ico {
  width: 34px;
  height: 34px;
  border-radius: 10px;
  background: rgba(61, 220, 132, 0.14);
  color: #3ddc84;
  display: grid;
  place-items: center;
  flex: none;
}
.dl-txt {
  display: flex;
  flex-direction: column;
  line-height: 1.15;
  text-align: left;
}
.dl-txt small {
  font-size: 0.72rem;
  font-weight: 600;
  letter-spacing: 0.01em;
  color: rgba(255, 255, 255, 0.72);
}
.dl-txt b {
  font-size: 0.96rem;
  font-weight: 700;
}
.dl-act {
  width: 30px;
  height: 30px;
  border-radius: 9px;
  background: rgba(255, 255, 255, 0.1);
  color: #fff;
  display: grid;
  place-items: center;
  margin-left: 4px;
}
.ticks {
  list-style: none;
  padding: 0;
  margin: 26px 0 0;
  display: flex;
  gap: 20px;
  flex-wrap: wrap;
  color: var(--muted);
  font-size: 0.88rem;
  font-weight: 600;
}
.ticks li {
  display: inline-flex;
  align-items: center;
  gap: 6px;
}
.ticks svg {
  color: var(--brand);
}
.hero-art {
  position: relative;
  height: 640px;
  display: grid;
  place-items: center;
}
.ph-front {
  position: relative;
  z-index: 2;
  animation: bob 6s ease-in-out infinite;
}
/* HP belakang: 3D menyamping, layar menghadap ke tengah. */
.hero-art {
  perspective: 1600px;
}
.ph-back {
  position: absolute;
  z-index: 1;
  left: 0;
  top: 60px;
  transform-style: preserve-3d;
  transform: rotateY(34deg) rotateX(8deg) rotateZ(-5deg);
  transform-origin: 60% 50%;
  animation: turn 7s ease-in-out infinite;
}
/* Ketebalan bodi di sisi kiri: tumpukan bayangan warna rangka + bayangan jatuh di lantai. */
.ph-back :deep(.phone) {
  box-shadow:
    inset 0 0 0 1.5px rgba(255, 255, 255, 0.18),
    inset 0 0 0 4px #0c0d0f,
    -1px 0 0 #3d3f43,
    -2px 0 0 #36383c,
    -3px 1px 0 #2f3135,
    -4px 1px 0 #2a2c30,
    -5px 1px 0 #25272a,
    -6px 2px 0 #212226,
    -7px 2px 0 #1c1d20,
    -8px 2px 0 #18191c,
    -40px 50px 60px -20px rgba(15, 33, 25, 0.45);
}
/* Kilau cahaya di kaca layar. */
.ph-back :deep(.screen)::after {
  content: "";
  position: absolute;
  inset: 0;
  pointer-events: none;
  background: linear-gradient(
    115deg,
    rgba(255, 255, 255, 0.28) 0%,
    rgba(255, 255, 255, 0) 38%,
    rgba(255, 255, 255, 0) 70%,
    rgba(255, 255, 255, 0.08) 100%
  );
}
/* Kartu status bergantian: di kanan bawah pada desktop, di tengah bawah pada ponsel. */
.float.f3 {
  right: 6%;
  bottom: 56px;
  flex-direction: column;
  align-items: center;
  gap: 6px;
  min-width: 260px;
  white-space: nowrap;
  color: var(--brand-700);
}
.msg {
  display: inline-flex;
  align-items: center;
  gap: 8px;
}
.msg svg {
  color: var(--accent);
  flex: none;
}
.steps-dots {
  display: flex;
  gap: 5px;
}
.steps-dots i {
  width: 6px;
  height: 6px;
  border-radius: 99px;
  background: var(--line-strong);
  transition:
    width 0.3s,
    background 0.3s;
}
.steps-dots i.on {
  width: 16px;
  background: var(--brand);
}
.shot-enter-active,
.shot-leave-active {
  transition: opacity 0.35s ease;
}
.shot-enter-from,
.shot-leave-to {
  opacity: 0;
}
.msg-enter-active,
.msg-leave-active {
  transition:
    opacity 0.25s,
    transform 0.25s;
}
.msg-enter-from {
  opacity: 0;
  transform: translateY(8px);
}
.msg-leave-to {
  opacity: 0;
  transform: translateY(-8px);
}
/* Putaran 3D di ponsel: berayun kiri-kanan agar ketebalan & kilau kaca terlihat. */
@keyframes turn-m {
  0%,
  100% {
    transform: rotateY(30deg) rotateX(8deg) rotateZ(-4deg) translateY(0);
  }
  50% {
    transform: rotateY(12deg) rotateX(4deg) rotateZ(-1deg) translateY(-10px);
  }
}
@keyframes turn {
  0%,
  100% {
    transform: rotateY(34deg) rotateX(8deg) rotateZ(-5deg) translateY(0);
  }
  50% {
    transform: rotateY(26deg) rotateX(6deg) rotateZ(-4deg) translateY(-8px);
  }
}
.float {
  position: absolute;
  z-index: 3;
  background: #fff;
  border: 1px solid var(--line);
  border-radius: 16px;
  padding: 12px 14px;
  box-shadow: var(--shadow-lg);
  font-size: 0.85rem;
  font-weight: 600;
  color: var(--ink-2);
  display: flex;
  flex-direction: column;
}
.float b {
  font-size: 1.6rem;
  color: var(--brand);
  letter-spacing: -0.03em;
  line-height: 1;
}
.float small {
  color: var(--muted);
  font-weight: 500;
}
.f1 {
  right: 0;
  top: 110px;
  animation: bob 5s ease-in-out infinite reverse;
}
@keyframes bob {
  0%,
  100% {
    transform: translateY(0);
  }
  50% {
    transform: translateY(-10px);
  }
}

/* ---------- section umum ---------- */
.sec {
  padding: 96px 0;
}
.sec.alt {
  background: var(--bg);
}
.sec-head {
  text-align: center;
  max-width: 680px;
  margin: 0 auto 48px;
}
.sec-head.left {
  text-align: left;
  margin: 0;
}
.sec-head h2,
.show-copy h2,
.sdg h2,
.cta h2 {
  font-size: clamp(1.7rem, 3.2vw, 2.5rem);
  font-weight: 800;
  letter-spacing: -0.035em;
  line-height: 1.15;
  margin: 10px 0 12px;
}
.sec-head p {
  color: var(--muted);
  font-size: 1.05rem;
}
.eyebrow-l {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  font-size: 0.86rem;
  font-weight: 800;
  letter-spacing: 0.01em;
  color: var(--accent-700);
}
.eyebrow-l.light {
  color: var(--accent-100);
}

/* ---------- reveal ---------- */
[data-reveal] {
  opacity: 0;
  transform: translateY(22px);
  transition:
    opacity 0.6s ease,
    transform 0.6s cubic-bezier(0.2, 0.7, 0.2, 1);
}
[data-reveal].shown {
  opacity: 1;
  transform: none;
}

/* ---------- masalah ---------- */
.probs {
  display: grid;
  grid-template-columns: repeat(4, 1fr);
  gap: 16px;
}
.prob {
  background: #fff;
  border: 1px solid var(--line);
  border-radius: 20px;
  padding: 22px;
  display: flex;
  flex-direction: column;
  gap: 8px;
}
.pi {
  width: 42px;
  height: 42px;
  border-radius: 12px;
  display: grid;
  place-items: center;
  background: var(--danger-50);
  color: var(--danger);
}
.prob b {
  font-size: 1.05rem;
}
.prob p {
  color: var(--muted);
  font-size: 0.92rem;
}

/* ---------- fitur ---------- */
.feats {
  display: grid;
  grid-template-columns: repeat(3, 1fr);
  gap: 18px;
}
.feat {
  background: #fff;
  border: 1px solid var(--line);
  border-radius: 22px;
  padding: 26px;
  transition:
    transform 0.25s,
    box-shadow 0.25s,
    opacity 0.6s;
}
.feat:hover {
  transform: translateY(-4px);
  box-shadow: var(--shadow-lg);
}
.feat h3 {
  font-size: 1.1rem;
  margin: 16px 0 8px;
}
.feat p {
  color: var(--muted);
  font-size: 0.94rem;
}
.fi {
  width: 48px;
  height: 48px;
  border-radius: 14px;
  display: grid;
  place-items: center;
}
.g .fi {
  background: var(--brand-50);
  color: var(--brand);
}
.o .fi {
  background: var(--accent-50);
  color: var(--accent-700);
}
.b .fi {
  background: var(--info-50);
  color: var(--info);
}
.p .fi {
  background: var(--stockout-50);
  color: var(--c-stockout);
}

/* ---------- langkah ---------- */
.steps {
  list-style: none;
  padding: 0;
  margin: 0;
  display: grid;
  grid-template-columns: repeat(4, 1fr);
  gap: 18px;
  counter-reset: s;
  position: relative;
}
.steps::before {
  content: "";
  position: absolute;
  top: 26px;
  left: 12%;
  right: 12%;
  border-top: 2px dashed var(--line-strong);
  z-index: 0;
}
.steps li {
  position: relative;
  z-index: 1;
  text-align: center;
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 8px;
  padding: 0 8px;
}
.sn {
  width: 54px;
  height: 54px;
  border-radius: 50%;
  display: grid;
  place-items: center;
  background: var(--brand);
  color: #fff;
  font-weight: 800;
  font-size: 1.2rem;
  box-shadow: 0 0 0 8px #fffdf9;
}
.steps b {
  font-size: 1.05rem;
  margin-top: 8px;
}
.steps p {
  color: var(--muted);
  font-size: 0.92rem;
}

/* ---------- tampilan mobile ---------- */
.sec.dark {
  background: var(--brand-900);
  color: #fff;
  position: relative;
  overflow: hidden;
}
.show {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 48px;
  align-items: center;
}
.show-copy .sub {
  color: rgba(255, 255, 255, 0.72);
  font-size: 1.05rem;
}
.tabs {
  display: flex;
  flex-direction: column;
  gap: 10px;
  margin-top: 28px;
}
.tab {
  text-align: left;
  border: 1px solid rgba(255, 255, 255, 0.12);
  background: rgba(255, 255, 255, 0.04);
  color: #fff;
  border-radius: 18px;
  padding: 16px 18px;
  font: inherit;
  cursor: pointer;
  display: flex;
  flex-direction: column;
  gap: 4px;
  transition:
    background 0.2s,
    border-color 0.2s;
}
.tab b {
  font-size: 1.02rem;
}
.tab span {
  color: rgba(255, 255, 255, 0.65);
  font-size: 0.9rem;
}
.tab:hover {
  background: rgba(255, 255, 255, 0.08);
}
.tab.on {
  background: #fff;
  color: var(--ink);
  border-color: #fff;
}
.tab.on span {
  color: var(--muted);
}
.tab.on b {
  color: var(--brand);
}
.tab:focus-visible {
  outline: none;
  box-shadow: 0 0 0 3px rgba(250, 220, 200, 0.6);
}
.show-art {
  position: relative;
  display: grid;
  place-items: center;
  min-height: 660px;
}
.glow {
  position: absolute;
  width: 440px;
  height: 440px;
  border-radius: 50%;
  background: radial-gradient(
    circle,
    rgba(232, 116, 59, 0.35),
    rgba(232, 116, 59, 0) 65%
  );
}
.swap-enter-active,
.swap-leave-active {
  transition:
    opacity 0.25s,
    transform 0.25s;
}
.swap-enter-from {
  opacity: 0;
  transform: translateY(16px) scale(0.98);
}
.swap-leave-to {
  opacity: 0;
  transform: translateY(-10px) scale(0.98);
}

/* ---------- dashboard ---------- */
.dash-art {
  position: relative;
  max-width: 1040px;
  margin: 0 auto;
}
.web-shot {
  width: 100%;
  height: 100%;
  display: block;
  object-fit: cover;
  object-position: top center;
}
.side-phone {
  position: absolute;
  right: 0;
  bottom: 0;
}
.note {
  text-align: center;
  color: var(--muted);
  font-size: 0.82rem;
  margin-top: 60px;
}

/* ---------- sdg ---------- */
.sdg {
  display: grid;
  grid-template-columns: 200px 1fr;
  gap: 40px;
  align-items: center;
  max-width: 900px;
}
.sdg-badge {
  aspect-ratio: 1;
  border-radius: 24px;
  background: #bf8b2e;
  color: #fff;
  padding: 20px;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  box-shadow: var(--shadow-lg);
}
.sdg-badge b {
  font-size: 4rem;
  line-height: 1;
  letter-spacing: -0.04em;
}
.sdg-badge span {
  font-weight: 700;
  font-size: 0.95rem;
  line-height: 1.25;
}
.sdg p {
  color: var(--ink-2);
  font-size: 1.02rem;
  margin-bottom: 10px;
}

/* ---------- faq ---------- */
.faq-wrap {
  display: grid;
  grid-template-columns: 0.8fr 1.2fr;
  gap: 48px;
}
.faqs {
  display: flex;
  flex-direction: column;
  gap: 10px;
}
.faq {
  border: 1px solid var(--line);
  border-radius: 16px;
  background: #fff;
}
.faq button {
  width: 100%;
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 12px;
  text-align: left;
  background: none;
  border: 0;
  font: inherit;
  font-weight: 700;
  font-size: 1rem;
  color: var(--ink);
  padding: 18px 20px;
  cursor: pointer;
}
.faq button svg {
  flex: none;
  color: var(--muted);
  transition: transform 0.2s;
}
.faq.open button svg {
  transform: rotate(180deg);
}
.ans {
  padding: 0 20px 18px;
  color: var(--muted);
  line-height: 1.6;
}

/* ---------- cta & footer ---------- */
.cta {
  background: linear-gradient(135deg, var(--brand-700), var(--brand-900));
  color: #fff;
  padding: 90px 0;
  text-align: center;
}
.cta-in {
  max-width: 720px;
}
.cta-logo {
  width: 72px;
  height: 72px;
  background: #fff;
  border-radius: 22px;
  display: inline-grid;
  place-items: center;
}
.cta p {
  color: rgba(255, 255, 255, 0.75);
  font-size: 1.05rem;
}
.foot {
  padding: 28px 0 22px;
  border-top: 1px solid var(--line);
  background: #fffdf9;
}
.foot-in {
  display: flex;
  flex-direction: column;
  gap: 18px;
}
.foot-top {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 16px 24px;
  flex-wrap: wrap;
}
.foot-contact {
  display: flex;
  flex-direction: column;
  align-items: flex-end;
  gap: 6px;
}
.foot-bottom {
  padding-top: 14px;
  border-top: 1px solid var(--line-2);
  text-align: center;
}
.foot-link {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  color: var(--ink-2);
  font-size: 0.88rem;
  font-weight: 600;
  text-decoration: none;
}
.foot-link:hover {
  color: var(--brand);
  text-decoration: underline;
}

/* ---------- responsif ---------- */
@media (max-width: 1024px) {
  .hero-in,
  .show {
    grid-template-columns: 1fr;
  }
  .hero-copy {
    text-align: center;
  }
  .lead {
    margin: 0 auto;
  }
  .hero-cta,
  .hero-dl,
  .ticks {
    justify-content: center;
  }
  .feats {
    grid-template-columns: repeat(2, 1fr);
  }
  .probs {
    grid-template-columns: repeat(2, 1fr);
  }
  .steps {
    grid-template-columns: repeat(2, 1fr);
    row-gap: 32px;
  }
  .steps::before {
    display: none;
  }
  .faq-wrap {
    grid-template-columns: 1fr;
    gap: 24px;
  }
}
@media (max-width: 860px) {
  .links {
    display: none;
    position: absolute;
    top: 68px;
    left: 0;
    right: 0;
    flex-direction: column;
    gap: 4px;
    background: #fffdf9;
    padding: 12px 24px 20px;
    border-bottom: 1px solid var(--line);
    margin: 0;
    box-shadow: var(--shadow);
  }
  .links.open {
    display: flex;
  }
  .links a {
    padding: 10px 14px;
  }
  .nav-cta {
    display: none;
  }
  .nav-cta-mobile {
    display: flex;
    flex-direction: column;
    gap: 8px;
    margin-top: 8px;
  }
  .burger {
    display: grid;
  }
}
@media (max-width: 640px) {
  .hero {
    padding: 16px 0 40px;
  }
  .hero-in {
    gap: 18px;
  }
  .hero h1 {
    font-size: 2rem;
    margin: 10px 0;
  }
  .lead {
    font-size: 0.94rem;
    line-height: 1.5;
  }
  .hero-cta {
    margin-top: 16px;
  }
  .ticks {
    margin-top: 14px;
    gap: 8px 14px;
    font-size: 0.82rem;
  }
  .hero-art {
    height: 430px;
    place-items: start center;
    padding-top: 4px;
    perspective: 1100px;
  }
  /* Di ponsel: tampilkan HP 3D berlayar Scan (bukan HP 2D) yang berputar pelan. */
  .ph-front,
  .f1 {
    display: none;
  }
  .ph-back {
    position: relative;
    left: auto;
    top: auto;
    zoom: 0.78;
    animation: turn-m 6s ease-in-out infinite;
  }
  .float.f3 {
    left: 50%;
    right: auto;
    bottom: 4px;
    transform: translateX(-50%);
  }
  .feats,
  .probs {
    grid-template-columns: 1fr;
  }
  .sec {
    padding: 64px 0;
  }
  .dash-art {
    padding-right: 0;
  }
  .side-phone {
    display: none;
  }
  .note {
    margin-top: 20px;
  }
  .sdg {
    grid-template-columns: 1fr;
    text-align: center;
  }
  .sdg-badge {
    width: 160px;
    margin: 0 auto;
  }
  .show-art {
    min-height: 0;
  }
  .foot-top {
    flex-direction: column;
    align-items: flex-start;
  }
  .foot-contact {
    align-items: flex-start;
  }
  .foot-bottom {
    text-align: left;
  }
}
@media (prefers-reduced-motion: reduce) {
  .shot-enter-active,
  .shot-leave-active,
  .msg-enter-active,
  .msg-leave-active {
    transition: none;
  }
  .ph-front,
  .f1,
  .ph-back {
    animation: none;
  }
  [data-reveal] {
    transition: none;
  }
}
</style>
