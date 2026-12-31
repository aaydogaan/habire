import 'package:flutter/material.dart';
import '../core/calorie.dart';
import '../core/walk.dart';
import 'theme.dart';

/// Günün hesabı: ne yaktın, ne yedin, ne kadar açık kaldı.
void openBalance(BuildContext context, DateTime day) => sheet(context, BalanceSheet(day: day));

class BalanceSheet extends StatelessWidget {
  final DateTime day;
  const BalanceSheet({super.key, required this.day});
  @override
  Widget build(BuildContext context) {
    final b = store.balanceOn(day);
    if (b == null) return Text('Bu güne yemek yazılmamış.', style: ts(17));
    final today = dayKey(day) == dayKey(store.now()), gap = b.gap, extra = b.walk - b.plannedWalk;
    final grams = (gap.abs() / kcalPerKg * 100).round() * 10;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Günün hesabı, ${dayName(day).toLowerCase()}', style: ts(17, w: 700, color: c.mute)),
      const SizedBox(height: 4),
      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
          child: Text('${n0(gap.abs())} kcal ${gap >= 0 ? 'açık' : 'fazla'}', style: ts(38, w: 800, h: 1.15))),
      const SizedBox(height: 4),
      Text('${today ? 'Gün böyle biterse. ' : ''}${grams < 10 ? 'Neredeyse başa baş.' : 'Kabaca $grams gram yağ eder.'}', style: ts(16, color: c.mute)),
      const SizedBox(height: 16),
      InfoRow('Dinlenme ve gündelik hareket', n0(b.rest)),
      InfoRow(b.measured ? 'Yürüyüşün eklediği' : 'Yürüyüş, varsayılan', '+${n0(b.walk)}'),
      InfoRow('Yaktığın', n0(b.rest.round() + b.walk.round())),
      InfoRow('Yediğin', '−${n0(b.eaten)}'),
      InfoRow(gap >= 0 ? 'Açığın' : 'Fazlan', '${n0(gap.abs())} kcal', last: true),
      const SizedBox(height: 10),
      Text(
        '${b.measured ? '${n0(store.stepsOn(day)!)} adım toplam ${n0(store.walkOn(day)!.kcal)} kcal yaktırdı. Bunun ${n0(store.walkOn(day)!.kcal - b.walk)} kadarını otursan da harcardın, o kısım üst satırda. ' : ''}'
        'Yeme payın hesaplanırken günde yaklaşık 10 bin adım zaten sayıldı, o yüzden yürüyüş payının üstüne ayrıca eklenmez. '
        '${!b.measured ? 'Bu günün adımı okunmadığı için 10 bin adım varsayıldı.'
            : extra.abs() < 15 ? 'Bu günkü yürüyüşün tam planlandığı kadar.'
            : extra > 0 ? 'Bu gün plandan fazla yürüdün, açığın ${n0(extra)} kcal büyüdü.'
            : 'Bu gün plandan ${today ? 'şimdilik ' : ''}az yürüdün, açığın ${n0(-extra)} kcal küçüldü.'}',
        style: ts(15.5, h: 1.45, color: c.mute),
      ),
      const SizedBox(height: 18),
      Btn('Tamam', onTap: () => Navigator.pop(context)),
    ]);
  }
}
