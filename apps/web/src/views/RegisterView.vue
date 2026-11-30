<script setup lang="ts">
import { onUnmounted, reactive, ref } from "vue";
import { useRouter } from "vue-router";
import { UserPlus, Mail, ArrowLeft } from "lucide-vue-next";
import AuthLayout from "../components/AuthLayout.vue";
import PasswordInput from "../components/PasswordInput.vue";
import GoogleSignInButton from "../components/GoogleSignInButton.vue";
import { useAuth } from "../stores/auth";
import { api, ApiError, errMsg } from "../api/client";

const auth = useAuth();
const router = useRouter();
const form = reactive({
  name: "",
  email: "",
  password: "",
  store_name: "",
  otp: "",
});
const fields = ref<Record<string, string>>({});
const error = ref("");
const loading = ref(false);
/** 1 = isi data, 2 = masukkan kode OTP dari email. */
const step = ref<1 | 2>(1);
const sentTo = ref("");
const cooldown = ref(0);
let timer: ReturnType<typeof setInterval> | undefined;

function startCooldown(sec: number) {
  cooldown.value = sec;
  clearInterval(timer);
  timer = setInterval(() => {
    cooldown.value -= 1;
    if (cooldown.value <= 0) clearInterval(timer);
  }, 1000);
}
onUnmounted(() => clearInterval(timer));

/** Cek isian di sisi klien dulu supaya kode OTP tidak terbuang karena form belum lengkap. */
function localCheck() {
  const f: Record<string, string> = {};
  if (!form.name.trim()) f.name = "Nama wajib diisi.";
  if (!form.store_name.trim()) f.store_name = "Nama usaha wajib diisi.";
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(form.email.trim()))
    f.email = "Email tidak valid.";
  if (form.password.length < 8) f.password = "Kata sandi minimal 8 karakter.";
  fields.value = f;
  return Object.keys(f).length === 0;
}

async function sendOtp() {
  error.value = "";
  if (step.value === 1 && !localCheck()) return;
  loading.value = true;
  try {
    const r = await api.post<{ email: string; resend_after_seconds: number }>(
      "/api/v1/auth/register/otp",
      { email: form.email.trim() },
    );
    sentTo.value = r.email;
    form.otp = "";
    step.value = 2;
    startCooldown(r.resend_after_seconds);
  } catch (e) {
    if (e instanceof ApiError && Object.keys(e.fields).length) {
      fields.value = e.fields;
      step.value = 1;
    } else error.value = errMsg(e);
  } finally {
    loading.value = false;
  }
}

async function submit() {
  error.value = "";
  fields.value = {};
  loading.value = true;
  try {
    await auth.register({ ...form, otp: form.otp.trim() });
    router.push({ name: "onboarding" });
  } catch (e) {
    if (e instanceof ApiError && Object.keys(e.fields).length) {
      fields.value = e.fields;
      if (!e.fields.otp) step.value = 1;
    } else error.value = errMsg(e);
  } finally {
    loading.value = false;
  }
}

function back() {
  step.value = 1;
  error.value = "";
  fields.value = {};
}

async function onGoogle(idToken: string) {
  error.value = "";
  fields.value = {};
  loading.value = true;
  try {
    const res = await auth.loginWithGoogle(idToken, form.store_name.trim());
    if (res.store && !res.store.onboarding_done) {
      router.push({ name: "onboarding" });
    } else {
      router.push({ name: "dashboard" });
    }
  } catch (e) {
    error.value = errMsg(e);
  } finally {
    loading.value = false;
  }
}
</script>

<template>
  <AuthLayout>
    <template v-if="step === 1">
      <h1>Daftarkan usaha Anda</h1>
      <p class="muted sub">
        Satu akun untuk satu kantin/katering. Daftar instan dengan Google atau
        verifikasi email dengan kode OTP.
      </p>
      <GoogleSignInButton
        text="signup_with"
        :disabled="loading"
        @credential="onGoogle"
        @error="(m) => (error = m)"
      />
      <div class="or" role="separator"><span>atau daftar dengan email</span></div>
      <form class="stack" novalidate @submit.prevent="sendOtp">
        <div class="field">
          <label for="name">Nama Anda</label>
          <input
            id="name"
            v-model="form.name"
            class="input"
            :class="{ invalid: fields.name }"
            autocomplete="name"
            placeholder="Nama lengkap"
          />
          <span v-if="fields.name" class="err">{{ fields.name }}</span>
        </div>
        <div class="field">
          <label for="store">Nama usaha</label>
          <input
            id="store"
            v-model="form.store_name"
            class="input"
            :class="{ invalid: fields.store_name }"
            placeholder="Nama usaha"
          />
          <span v-if="fields.store_name" class="err">{{
            fields.store_name
          }}</span>
        </div>
        <div class="field">
          <label for="email">Email</label>
          <input
            id="email"
            v-model="form.email"
            class="input"
            :class="{ invalid: fields.email }"
            type="email"
            autocomplete="email"
            placeholder="nama@mail.com"
          />
          <span v-if="fields.email" class="err">{{ fields.email }}</span>
        </div>
        <div class="field">
          <label for="pw">Kata sandi</label>
          <PasswordInput
            id="pw"
            v-model="form.password"
            :invalid="!!fields.password"
            autocomplete="new-password"
          />
          <span v-if="fields.password" class="err">{{ fields.password }}</span>
          <span v-else class="hint">Minimal 8 karakter.</span>
        </div>
        <div v-if="error" class="alert danger" role="alert">{{ error }}</div>
        <button class="btn btn-primary btn-block" :disabled="loading">
          <Mail :size="18" />
          {{ loading ? "Mengirim kode…" : "Kirim kode verifikasi" }}
        </button>
      </form>
    </template>

    <template v-else>
      <button class="btn btn-ghost btn-sm back" type="button" @click="back">
        <ArrowLeft :size="16" /> Ubah data
      </button>
      <h1>Cek email Anda</h1>
      <p class="muted sub">
        Kode 6 digit sudah dikirim ke <b>{{ sentTo }}</b
        >. Cek juga folder Spam/Promosi bila belum masuk.
      </p>
      <form class="stack" novalidate @submit.prevent="submit">
        <div class="field">
          <label for="otp">Kode verifikasi</label>
          <input
            id="otp"
            v-model="form.otp"
            class="input otp"
            :class="{ invalid: fields.otp }"
            inputmode="numeric"
            autocomplete="one-time-code"
            maxlength="6"
            placeholder="••••••"
            autofocus
            @input="form.otp = form.otp.replace(/\D/g, '')"
          />
          <span v-if="fields.otp" class="err">{{ fields.otp }}</span>
          <span v-else class="hint">Kode berlaku 10 menit.</span>
        </div>
        <div v-if="error" class="alert danger" role="alert">{{ error }}</div>
        <button
          class="btn btn-primary btn-block"
          :disabled="loading || form.otp.length !== 6"
        >
          <UserPlus :size="18" />
          {{ loading ? "Memverifikasi…" : "Verifikasi & buat akun" }}
        </button>
      </form>
      <p class="alt">
        Tidak menerima kode?
        <button
          class="link"
          type="button"
          :disabled="cooldown > 0 || loading"
          @click="sendOtp"
        >
          {{ cooldown > 0 ? `Kirim ulang (${cooldown} dtk)` : "Kirim ulang" }}
        </button>
      </p>
    </template>
    <p class="alt">
      Sudah punya akun? <RouterLink to="/masuk">Masuk</RouterLink>
    </p>
  </AuthLayout>
</template>

<style scoped>
.sub {
  margin: 6px 0 20px;
}
.or {
  display: flex;
  align-items: center;
  gap: 12px;
  margin: 18px 0;
  color: var(--muted);
  font-size: 0.84rem;
}
.or::before,
.or::after {
  content: "";
  flex: 1;
  height: 1px;
  background: var(--line);
}
.alt {
  margin-top: 20px;
  text-align: center;
  font-size: 0.9rem;
  color: var(--muted);
}
.back {
  margin: 0 0 14px -8px;
}
.otp {
  font-size: 1.6rem;
  font-weight: 800;
  letter-spacing: 0.6em;
  text-align: center;
}
.link {
  border: 0;
  background: none;
  padding: 0;
  font: inherit;
  font-weight: 700;
  color: var(--brand);
  cursor: pointer;
}
.link:disabled {
  color: var(--muted);
  cursor: default;
}
</style>
