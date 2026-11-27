// Uji tata letak layar yang sulit dicoba manual (Scan butuh foto + AI):
// memastikan tidak ada overflow pada lebar ponsel kecil dan stepper bekerja.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sajitepat/core/models.dart';
import 'package:sajitepat/features/onboarding/onboarding_screen.dart';
import 'package:sajitepat/features/scan/scan_review_screen.dart';
import 'package:sajitepat/widgets/common.dart';

LedgerScan _scan() => LedgerScan.fromJson({
      'id': 'scan-1',
      'status': 'needs_review',
      'provider': 'test',
      'error_message': null,
      'duration_ms': 1200,
      'has_image': false,
      'created_at': '2026-11-26T08:00:00Z',
      'rows': [
        {'index': 0, 'raw_text': '17/11 Geprek 48 46 1', 'business_date': '2026-11-17', 'menu_text': 'Geprek', 'menu_id': null, 'sold': 46, 'produced': 48, 'wasted': 1, 'stockout': false, 'needs_review': false, 'issues': [], 'duplicate': false},
        {'index': 1, 'raw_text': 'Mie grg 40 3? 1', 'business_date': '2026-11-17', 'menu_text': 'Mie grg', 'menu_id': null, 'sold': null, 'produced': 40, 'wasted': 1, 'stockout': null, 'needs_review': true, 'issues': ['terjual_kosong', 'menu_perlu_konfirmasi'], 'duplicate': false},
        {'index': 2, 'raw_text': '1?/11 Nasgor kampung 36 33 1', 'business_date': null, 'menu_text': 'Nasi Goreng Kampung Spesial Pedas', 'menu_id': null, 'sold': 33, 'produced': 36, 'wasted': 1, 'stockout': true, 'needs_review': true, 'issues': ['tanggal_kosong'], 'duplicate': true},
      ],
    });

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('Tinjau hasil scan tidak overflow di layar 360px', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(child: MaterialApp(home: ScanReviewScreen(scan: _scan()))));
    await tester.pump();
    expect(find.text('Tinjau hasil scan'), findsOneWidget);
    expect(find.textContaining('3 baris terbaca'), findsOneWidget);
    // Baris "perlu dicek" terbuka otomatis → stepper tampil.
    expect(find.byType(PortionStepper), findsWidgets);
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('PortionStepper: + dari kosong menjadi 1, − tidak di bawah 0', (tester) async {
    int? v;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, set) => PortionStepper(label: 'Terjual', value: v, onChanged: (x) => set(() => v = x)),
        ),
      ),
    ));
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pump();
    expect(v, 1);
    await tester.tap(find.byIcon(Icons.remove_rounded));
    await tester.pump();
    expect(v, 0);
    await tester.tap(find.byIcon(Icons.remove_rounded));
    await tester.pump();
    expect(v, 0);
  });

  testWidgets('Onboarding langkah 1 tampil tanpa overflow di 360px', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: OnboardingScreen())));
    await tester.pump();
    expect(find.text('Kenalkan usahamu'), findsOneWidget);
    // Buffer & zona waktu sudah dipindah ke Pengaturan; langkah 1 hanya nama usaha.
    expect(find.text('Nama usaha'), findsOneWidget);
    expect(find.textContaining('buffer'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MoneyField memberi titik ribuan dan mengirim angka murni', (tester) async {
    int? v;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: MoneyField(label: 'Harga', value: null, onChanged: (x) => v = x))));
    await tester.enterText(find.byType(TextField), '1200000');
    await tester.pump();
    expect(find.text('1.200.000'), findsOneWidget);
    expect(v, 1200000);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(v, isNull);
  });
}
