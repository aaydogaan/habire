import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'theme.dart';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final code = TextEditingController();
  bool busy = false;
  String message = 'Barkodu çerçeveye getir';
  String last = '';

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> _find(String s) async {
    if (busy || s.isEmpty || s == last) return;
    setState(() {
      busy = true;
      last = s;
      message = 'Aranıyor';
    });
    try {
      final f = store.index.byId['off-$s'] ?? await store.off.barcode(s);
      if (!mounted) return;
      if (f != null) {
        HapticFeedback.mediumImpact();
        Navigator.pop(context, f);
        return;
      }
      message = 'Bu ürün kayıtlı değil. Adını yazarak ekleyebilirsin.';
    } catch (_) {
      message = 'Ürün veritabanına ulaşamadım. İnternetini kontrol et.';
      last = '';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: navy,
        body: Stack(children: [
          Positioned.fill(
            child: MobileScanner(
              onDetect: (r) => _find(r.barcodes.firstOrNull?.rawValue ?? ''),
              errorBuilder: (_, __) => Center(child: Padding(padding: const EdgeInsets.all(40),
                  child: Text('Kamera açılamadı. Barkod numarasını aşağıya yazabilirsin.', textAlign: TextAlign.center,
                      style: ts(17, w: 600, color: snow)))),
            ),
          ),
          IgnorePointer(
            child: Center(child: Container(width: 280, height: 170,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(34), border: Border.all(color: Colors.white, width: 3)))),
          ),
          SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Align(alignment: Alignment.centerLeft, child: IconBtn(Icons.close_rounded, 'Kapat', bg: Colors.white, fg: navy, onTap: () => Navigator.pop(context))),
                const Spacer(),
                Text(message, textAlign: TextAlign.center, style: ts(17, w: 700, color: Colors.white)),
                const SizedBox(height: 14),
                TextField(
                  controller: code,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.search,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onSubmitted: (s) {
                    last = '';
                    _find(s);
                  },
                  style: ts(17, w: 650, color: navy),
                  decoration: field('Numarayı elle yaz').copyWith(fillColor: Colors.white, hintStyle: ts(16, color: Palette.light.mute)),
                ),
              ]),
            ),
          ),
        ]),
      );
}
