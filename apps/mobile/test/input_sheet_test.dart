import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sajitepat/features/home/home_shell.dart';

void main() {

  testWidgets('Lembar Input: 3 pilihan tampil tanpa overflow di layar 360px', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(child: FilledButton(onPressed: () => showInputSheet(context), child: const Text('buka'))),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah data penjualan'), findsOneWidget);
    expect(find.text('Scan buku catatan'), findsOneWidget);
    expect(find.text('Impor CSV / Excel'), findsOneWidget);
    expect(find.text('Input manual'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // "Input manual" menutup lembar dan pindah ke tab Rekap (indeks 2).
    homeTab.value = 0;
    await tester.tap(find.text('Input manual'));
    await tester.pumpAndSettle();
    expect(homeTab.value, 2);
    expect(find.text('Tambah data penjualan'), findsNothing);
  });

  // Taskbar + tombol "+" di layar sempit: tidak boleh ada overflow (bug "BOTTOM OVERFLOWED BY 6 PIXELS").
  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets('Taskbar tanpa overflow di lebar ${width.toInt()}px', (tester) async {
      tester.view.physicalSize = Size(width * 3, 760 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      var opened = 0;
      var tab = 0;
      await tester.pumpWidget(MaterialApp(
        home: StatefulBuilder(
          builder: (context, set) => Scaffold(
            body: const SizedBox.expand(),
            floatingActionButton: InputFab(onPressed: () => opened++),
            floatingActionButtonLocation: const LoweredCenterDocked(),
            bottomNavigationBar: AppBottomBar(tab: tab, onTab: (i) => set(() => tab = i), onInput: () => opened++),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Input'), findsNothing);
      for (final label in ['Beranda', 'Rencana', 'Riwayat', 'Lainnya']) {
        expect(find.text(label), findsOneWidget);
      }
      // Tombol "+" berada di tengah horizontal dan menonjol di atas taskbar.
      final fab = tester.getRect(find.byType(InputFab));
      final bar = tester.getRect(find.byType(AppBottomBar));
      expect((fab.center.dx - width / 2).abs() < 1, isTrue);
      expect(fab.top < bar.top, isTrue);
      // Tidak terlalu tinggi: menonjol < 20px di atas taskbar.
      expect(bar.top - fab.top < 20, isTrue);
      await tester.tap(find.byType(InputFab));
      expect(opened, 1);
      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();
      expect(tab, 3);
      expect(tester.takeException(), isNull);
    });
  }
}
