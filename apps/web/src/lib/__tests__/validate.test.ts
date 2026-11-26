import { describe, expect, it } from 'vitest'
import { validateRecord, isBlank } from '../validate'
import { addDays, num, toNullableInt } from '../format'
import type { RecordInput } from '../../api/types'

const base: RecordInput = { menu_id: 'm', business_date: '2026-11-20', produced: null, sold: null, wasted: null, stockout: null, is_closed: false, note: null }
const today = '2026-11-26'

describe('validateRecord', () => {
  it('menerima hanya terjual', () => expect(validateRecord({ ...base, sold: 10 }, today)).toEqual({}))
  it('menolak terjual > diproduksi', () => expect(validateRecord({ ...base, produced: 5, sold: 6 }, today)).toHaveProperty('sold'))
  it('menolak terbuang > sisa', () => expect(validateRecord({ ...base, produced: 50, sold: 45, wasted: 6 }, today)).toHaveProperty('wasted'))
  it('menolak tanggal masa depan', () => expect(validateRecord({ ...base, business_date: '2026-11-27', sold: 1 }, today)).toHaveProperty('business_date'))
  it('menolak baris kosong yang bukan hari tutup', () => expect(validateRecord(base, today)).toHaveProperty('sold'))
  it('menerima hari tutup', () => expect(validateRecord({ ...base, is_closed: true }, today)).toEqual({}))
  it('isBlank', () => expect(isBlank(base)).toBe(true))
})

describe('format', () => {
  it('null ditampilkan sebagai tanda pisah, bukan 0', () => {
    expect(num(null)).toBe('—')
    expect(num(0)).toBe('0')
  })
  it('isian kosong menjadi null', () => {
    expect(toNullableInt('')).toBeNull()
    expect(toNullableInt('0')).toBe(0)
  })
  it('addDays melintasi bulan', () => expect(addDays('2026-11-30', 1)).toBe('2026-12-01'))
})
