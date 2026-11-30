// Tipe data sesuai kontrak REST /api/v1 (lihat packages/api-contract/openapi.yaml).
// null = tidak diketahui; 0 = diketahui nol.

export interface User {
  id: string; email: string; name: string; created_at: string
  has_password?: boolean; google_email?: string | null
}
export interface Store {
  id: string; name: string; timezone: string; buffer_percent: number; onboarding_done: boolean
  show_revenue?: boolean
  created_at: string; updated_at?: string
  /** Foto profil toko ("/media/…"), null = belum ada. */
  photo_url?: string | null
}
export interface AuthResponse { token: string; expires_at: string; user: User; store: Store; is_new?: boolean }

export interface Category { id: string; name: string; sort_order: number; menu_count: number; created_at: string; updated_at: string }

export interface Alias { id: string; menu_id: string; alias: string }
export interface Menu {
  id: string; name: string; unit: string
  price_idr: number | null; cost_per_portion_idr: number | null; capacity: number | null
  active: boolean; aliases: Alias[]; record_count: number; created_at: string; updated_at: string
  category_id: string | null; category_name: string | null
  /** Foto makanan ("/media/…"), null = belum ada. */
  photo_url?: string | null
}

export type Source = 'manual' | 'csv' | 'vision_confirmed'
export interface DailyRecord {
  id: string; menu_id: string; menu_name: string; business_date: string
  produced: number | null; sold: number | null; wasted: number | null; stockout: boolean | null
  is_closed: boolean; note: string | null; source: Source
  unsold: number | null; remaining_non_wasted: number | null; updated_at: string
}
export interface RecordInput {
  menu_id: string; business_date: string
  produced: number | null; sold: number | null; wasted: number | null; stockout: boolean | null
  is_closed: boolean; note: string | null
}

export interface UsedValue { date: string; sold: number; stockout: boolean }
export interface TrendDay { date: string; sold: number; expected: number; ratio: number }
export interface Rationale {
  method: string; summary: string; valid_days: number; needed_days: number; observations_used: number
  window_from: string; window_to: string; weekday: string; values_used: UsedValue[]
  estimate: number | null; mean: number | null; min: number | null; max: number | null
  buffer_percent: number; buffer_portions: number; capacity: number | null; capped_by_capacity: boolean
  stockout_days: number; excluded_stockout_days: number; unknown_stockout_days: number; closed_days: number
  no_input_days?: number
  base_estimate?: number | null; trend_factor?: number | null; trend_percent?: number | null
  trend_applied?: boolean; trend_days?: TrendDay[]
  warnings: string[]; formula: string
}
export interface Recommendation {
  id: string; menu_id: string; menu_name: string; target_date: string; method: string; model_version: string
  category_id: string | null; category_name: string | null
  predicted: number | null; recommended: number | null; final_quantity: number | null
  overridden: boolean; override_reason: string | null; rationale: Rationale
  generated_at: string; decided_at: string | null
  actual: { produced: number | null; sold: number | null; wasted: number | null; stockout: boolean | null; is_closed: boolean } | null
}
export interface RecommendationList { date: string; weekday: string; buffer_percent: number; items: Recommendation[] }

export interface MethodScore { name: string; label: string; n: number; mae: number | null; wape: number | null; bias: number | null; better_than_baselines: boolean }
export interface Backtest {
  menu_id: string; menu_name: string
  result: { days: number; from: string; to: string; scores: MethodScore[]; note: string
    points: { date: string; actual: number; engine: number; stat_v1: number; naive_last: number; mean_7: number }[] }
}

export interface Totals {
  records: number; produced: number; produced_known: number; sold: number; sold_known: number
  wasted: number; wasted_known: number; unsold: number; unsold_known: number
  stockout_days: number; stockout_known: number; closed_days: number
  waste_rate: number | null; sell_through: number | null
  waste_cost_idr: number | null; waste_cost_known: number; revenue_idr: number | null
}
export interface DayPoint { date: string; produced: number | null; sold: number | null; wasted: number | null; unsold: number | null; stockout_menus: number; recorded_menus: number }
export interface MenuTotals extends Totals { menu_id: string; menu_name: string; active: boolean }
export interface Summary {
  from: string; to: string; totals: Totals; series: DayPoint[]; per_menu: MenuTotals[]
  plan: { decided: number; compared: number; overridden: number; mae_plan_vs_sold: number | null; bias_plan_vs_sold: number | null }
  menus_active: number; records_ever: number; last_record_date: string | null; days_in_range: number; days_with_data: number
}

export interface ExistingSnapshot {
  produced: number | null; sold: number | null; wasted: number | null; stockout: boolean | null; is_closed: boolean
}
export interface RowError { field: string; message: string }
export interface PreviewRow {
  row_number: number; raw: Record<string, string>; parsed: RecordInput | null
  menu_name: string; errors: RowError[]; duplicate: boolean
  duplicate_changed?: boolean
  existing_record?: ExistingSnapshot | null
  /** Menu belum terdaftar: dibuat otomatis saat disimpan. */
  new_menu?: boolean
}
export interface NewMenu { name: string; category: string; category_exists: boolean }
export interface ImportSummary {
  total: number; valid: number; invalid: number; duplicates: number
  duplicates_changed?: number; duplicates_same?: number
  created?: number; replaced?: number; skipped?: number
  menus_created?: number; categories_created?: number
}
export interface Preview {
  import_id: string; filename: string; headers: string[]; mapping: Record<string, string>
  missing_fields: string[]; unknown_menus: string[]; rows: PreviewRow[]; summary: ImportSummary
  new_menus: NewMenu[]; auto_mapped: string[]; ai_source: string
}
export interface ImportItem { id: string; filename: string | null; status: string; summary: ImportSummary; created_at: string; committed_at: string | null }

export interface AuditEvent { id: string; type: string; actor_name: string | null; metadata: Record<string, unknown>; created_at: string }

export interface DraftRow {
  index: number; raw_text: string; business_date: string | null; menu_text: string | null
  menu_id: string | null; menu_name: string | null; sold: number | null; produced: number | null
  wasted: number | null; stockout: boolean | null; needs_review: boolean; issues: string[]; duplicate: boolean
  duplicate_changed?: boolean
  existing_record?: ExistingSnapshot | null
  page?: number
  new_menu?: NewMenu | null
}
export interface LedgerScan {
  id: string; status: 'processing' | 'needs_review' | 'failed' | 'confirmed' | 'discarded'; provider: string
  error_message: string | null; rows: DraftRow[]; duration_ms: number | null; has_image: boolean
  page_count?: number; pages_done?: number; page_errors?: string[]
  created_at: string; finished_at: string | null; confirmed_at: string | null; expires_at: string
}
export interface ScanConfig {
  enabled: boolean; provider: string; daily_limit: number; used_last_24h: number
  max_upload_mb: number; retention_days: number; max_pages: number
}
