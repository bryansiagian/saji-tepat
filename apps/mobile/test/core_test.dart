import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sajitepat/core/format.dart';
import 'package:sajitepat/core/models.dart';
import 'package:sajitepat/core/validate.dart';
import 'package:sajitepat/widgets/common.dart';

void main() {
  const today = '2026-11-26';
  RecordInput rec({int? p, int? s, int? w, bool? so, bool closed = false, String date = '2026-11-20'}) =>
      RecordInput(menuId: 'm', businessDate: date, produced: p, sold: s, wasted: w, stockout: so, isClosed: closed);

  group('validateRecord', () {
    test('hanya terjual valid', () => expect(validateRecord(rec(s: 10), today), isEmpty));
    test('terjual > diproduksi ditolak', () => expect(validateRecord(rec(p: 5, s: 6), today), contains('sold')));
    test('terbuang > sisa ditolak', () => expect(validateRecord(rec(p: 50, s: 45, w: 6), today), contains('wasted')));
    test('terbuang = sisa valid', () => expect(validateRecord(rec(p: 50, s: 45, w: 5), today), isEmpty));
    test('masa depan ditolak', () => expect(validateRecord(rec(s: 1, date: '2026-11-27'), today), contains('business_date')));
    test('kosong bukan tutup ditolak', () => expect(validateRecord(rec(), today), contains('sold')));
    test('hari tutup valid', () => expect(validateRecord(rec(closed: true), today), isEmpty));
  });

  test('null tidak sama dengan nol', () {
    expect(num0(null), dash);
    expect(num0(0), '0');
    expect(unsold(null, 3), isNull);
    expect(unsold(50, 45), 5);
  });

  test('RecordInput.toJson mengirim null, bukan 0', () {
    final j = rec(s: 3).toJson();
    expect(j['produced'], isNull);
    expect(j['wasted'], isNull);
    expect(j['sold'], 3);
  });

  test('addDays melintasi bulan', () => expect(addDays('2026-11-30', 1), '2026-12-01'));

  testWidgets('NumField kosong mengirim null', (tester) async {
    int? got = 99;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: NumField(label: 'Terjual', value: 5, onChanged: (v) => got = v))));
    await tester.enterText(find.byType(TextField), '');
    expect(got, isNull);
    await tester.enterText(find.byType(TextField), '12');
    expect(got, 12);
  });
}
