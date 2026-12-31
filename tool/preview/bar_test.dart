// Menüyü büyük boy PNG olarak çizer: flutter test tool/preview/bar_test.dart --update-goldens
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habire/ui/tab_bar.dart';
import 'package:habire/ui/theme.dart';

void main() => testWidgets('bar', (t) async {
      final b = File('assets/fonts/Manrope.ttf').readAsBytesSync();
      await (FontLoader('Manrope')..addFont(Future.value(ByteData.sublistView(b)))).load();
      t.view.physicalSize = const Size(1170, 1380);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Widget bar(int i, Palette p) => Builder(builder: (_) {
            c = p;
            return Container(color: p.bg, padding: const EdgeInsets.only(top: 14), child: LiquidBar(index: i, onTab: (_) {}, onAdd: () {}));
          });
      await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, home: Material(child: FittedBox(child: SizedBox(width: 390, height: 460, child: Column(children: [
        bar(0, Palette.light), bar(1, Palette.light), bar(2, Palette.light), bar(3, Palette.night), bar(0, Palette.night),
      ]))))));
      await t.pump(const Duration(seconds: 1));
      await expectLater(find.byType(FittedBox).first, matchesGoldenFile('bar.png'));
    });
