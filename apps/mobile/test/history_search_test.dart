import 'package:flutter_test/flutter_test.dart';
import 'package:sajitepat/core/models.dart';
import 'package:sajitepat/features/history/history_search.dart';

DailyRecord rec(String date, String menu, {int? sold, int? produced, int? wasted}) => DailyRecord.fromJson({
      'id': '$date-$menu',
      'menu_id': menu,
      'menu_name': menu,
      'business_date': date,
      'source': 'manual',
      'sold': sold,
      'produced': produced,
      'wasted': wasted,
      'unsold': (produced != null && sold != null) ? produced - sold : null,
      'stockout': false,
      'is_closed': false,
    });

void main() {
  final data = [
    rec('2026-11-25', 'Nasi Goreng', sold: 40, produced: 45, wasted: 2),
    rec('2026-11-25', 'Es Teh Manis', sold: 74, produced: 80, wasted: 3),
    rec('2026-11-24', 'Ayam Geprek', sold: 25, produced: 30, wasted: 0),
    rec('2026-10-25', 'Es Teh Manis', sold: 60, produced: 60, wasted: 0),
  ];
  List<String> find(String q) {
    final hq = HistoryQuery.parse(q);
    return data.where(hq.matches).map((r) => '${r.businessDate} ${r.menuName}').toList();
  }

  test('nama menu', () => expect(find('es teh'), ['2026-11-25 Es Teh Manis', '2026-10-25 Es Teh Manis']));
  test('angka bebas: terjual 25 ATAU tanggal 25', () {
    expect(find('25'), ['2026-11-25 Nasi Goreng', '2026-11-25 Es Teh Manis', '2026-11-24 Ayam Geprek', '2026-10-25 Es Teh Manis']);
  });
  test('terjual tepat', () => expect(find('terjual 40'), ['2026-11-25 Nasi Goreng']));
  test('terbuang tepat', () => expect(find('buang 3'), ['2026-11-25 Es Teh Manis']));
  test('sisa', () => expect(find('sisa 5'), ['2026-11-25 Nasi Goreng', '2026-11-24 Ayam Geprek']));
  test('tanggal lengkap', () => expect(find('25/11'), ['2026-11-25 Nasi Goreng', '2026-11-25 Es Teh Manis']));
  test('tanggal ISO', () => expect(find('2026-10-25'), ['2026-10-25 Es Teh Manis']));
  test('bulan', () => expect(find('okt'), ['2026-10-25 Es Teh Manis']));
  test('gabungan menu + tanggal', () => expect(find('es teh 25/11'), ['2026-11-25 Es Teh Manis']));
  test('gabungan menu + terbuang', () => expect(find('nasi buang 2'), ['2026-11-25 Nasi Goreng']));
  test('tgl 24', () => expect(find('tgl 24'), ['2026-11-24 Ayam Geprek']));
  test('penjelasan', () => expect(HistoryQuery.parse('es teh buang 3').describe(), 'menu "es teh" · terbuang 3'));
}
