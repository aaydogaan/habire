import 'package:flutter/material.dart';
import '../core/calorie.dart';
import '../core/food.dart';
import 'chat.dart';
import 'composer.dart';
import 'tab_bar.dart';
import 'theme.dart';

/// "Yesem mi?" sekmesi: önce soru, altında kalana sığan yemekler.
class AskPage extends StatelessWidget {
  AskPage({super.key});

  @override
  Widget build(BuildContext context) {
    final left = store.left, fits = store.fits(left);
    final used = store.treatsThisWeek, limit = store.treatLimit;
    final from = weekStart(store.now());
    final skipped = store.skips.where((s) => !DateTime.parse(s).isBefore(from)).length;
    return ListView(padding: EdgeInsets.fromLTRB(24, MediaQuery.paddingOf(context).top + 18, 24, navSpace(context) + 16), children: [
      Text('Yesem mi?', style: ts(38, w: 800, h: 1.1)),
      const SizedBox(height: 8),
      Text(left > 0 ? 'Bugün ${n0(left)} kcal yerin var.' : 'Bugünün payı doldu. Açsan yine de konuşalım.', style: ts(16.5, color: c.mute)),
      const SizedBox(height: 24),
      Press(
        onTap: () => openComposer(context, ask: true),
        child: Container(
          height: 68,
          padding: const EdgeInsets.only(left: 24, right: 9),
          decoration: ShapeDecoration(color: c.card, shape: StadiumBorder(side: BorderSide(color: c.line, width: 1.5))),
          child: Row(children: [
            Expanded(child: Text('Aklındaki ne?', style: ts(20, w: 700, color: c.mute))),
            Container(width: 50, height: 50, decoration: BoxDecoration(color: c.solid, shape: BoxShape.circle),
                child: Icon(Icons.arrow_forward_rounded, color: c.onSolid)),
          ]),
        ),
      ),
      const SizedBox(height: 34),
      if (fits.isNotEmpty) ...[
        Text('Şimdi ne yiyebilirim?', style: ts(21, w: 800)),
        const SizedBox(height: 2),
        Text('Kalana sığan, protein ağırlıklı seçenekler', style: ts(15, color: c.mute)),
        const SizedBox(height: 10),
        for (final p in fits) _row(context, p, left),
        const SizedBox(height: 30),
      ],
      Panel(child: InfoRow('Kayıtlarına sor', '', last: true, onTap: () => go(context, const ChatPage()))),
      const SizedBox(height: 30),
      Text('Bu hafta', style: ts(21, w: 800)),
      const SizedBox(height: 12),
      _fact('Tatlı hakkın', used >= limit ? 'bitti, pazartesi yenilenir' : '${limit - used} kaldı'),
      _fact('Vazgeçtiğin', '$skipped kez'),
    ]);
  }

  Widget _row(BuildContext context, Portion p, double left) => Press(
        onTap: () => openComposer(context, ask: true, start: p),
        label: '${p.food.name}, ${amountText(p)}, ${n0(p.kcal)} kalori',
        child: ExcludeSemantics(
          child: Container(
            constraints: const BoxConstraints(minHeight: 66),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
            child: Row(children: [
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.food.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(17, w: 700, h: 1.3)),
                  Text('${amountText(p)}, ${n0(p.protein)} g protein', style: ts(14.5, color: c.mute)),
                ]),
              ),
              Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(n0(p.kcal), style: ts(17, w: 800, h: 1.3)),
                Text('${n0(left.round() - p.kcal.round())} kalır', style: ts(14.5, color: c.mute)),
              ]),
            ]),
          ),
        ),
      );

  Widget _fact(String a, String b) => Container(
        constraints: const BoxConstraints(minHeight: 54),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
        child: Row(children: [Expanded(child: Text(a, style: ts(16.5, w: 650))), Text(b, style: ts(16, w: 700, color: c.mute))]),
      );
}
