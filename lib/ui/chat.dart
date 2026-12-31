import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/facts.dart';
import '../core/gemini.dart';
import 'liquid_h.dart';
import 'me.dart';
import 'theme.dart';

/// Kayıtlarına soru sorma. Konuşma saklanmaz, sayfa kapanınca biter.
class ChatPage extends StatefulWidget {
  const ChatPage({super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  static const ideas = ['Son bir ayda nasıl ilerledim?', 'En çok hangi yemekleri yiyorum?', 'Geçen hafta ne yemiştim?', 'En düzenli haftam hangisiydi?',
    'Kaç gündür kilom değişmiyor?', 'Hafta sonları ne değişiyor?', 'Hangi günler daha çok yürüyorum?', 'Bu ay kaç kez dışarıda yedim?', 'Bu hafta neyi iyileştirebilirim?'];
  final input = TextEditingController();
  final scroll = ScrollController();
  final talk = <(String, String?)>[];
  String? error;
  bool busy = false;

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _ask(String q) async {
    q = q.trim();
    if (q.isEmpty || busy) return;
    input.clear();
    setState(() {
      busy = true;
      error = null;
      talk.add((q, null));
    });
    _down();
    try {
      final before = [for (final (a, b) in talk) if (b != null) (a, b)];
      final r = await store.gemini.ask(await Gemini.readKey() ?? '', factsFor(store), before.length > 3 ? before.sublist(before.length - 3) : before, q);
      if (mounted) setState(() => talk.last = (q, r.replaceAll('**', '')));
    } on GeminiError catch (e) {
      if (mounted) {
        setState(() {
          talk.removeLast();
          error = e.message;
          input.text = q; // soru kaybolmasın
        });
      }
    }
    if (mounted) setState(() => busy = false);
    _down();
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.animateTo(scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
      });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final pad = MediaQuery.paddingOf(context), keys = MediaQuery.viewInsetsOf(context).bottom;
          final ready = store.hasKey && store.askOk;
          return Scaffold(
            backgroundColor: c.bg,
            resizeToAvoidBottomInset: false,
            body: Column(children: [
              Padding(
                padding: EdgeInsets.fromLTRB(20, pad.top + 10, 20, 8),
                child: Row(children: [
                  IconBtn(Icons.arrow_back_rounded, 'Geri', size: 44, bg: c.card, onTap: () => Navigator.pop(context)),
                  const Spacer(),
                  if (ready) Text('Bugün ${store.aiLeft} soru hakkın var', style: ts(14, w: 600, color: c.mute)),
                ]),
              ),
              Expanded(
                child: ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 8, 20, 20), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
                  Text('Kayıtlarına sor', style: ts(30, w: 800, h: 1.15)),
                  const SizedBox(height: 6),
                  if (!store.hasKey) ...[
                    Text('Bunun için Gemini anahtarın gerekiyor. Ayarlar\'dan bir kez bağlaman yeter.', style: ts(16.5, color: c.mute)),
                    const SizedBox(height: 18),
                    Btn('Ayarları aç', onTap: () => go(context, const SettingsPage())),
                  ] else if (!store.askOk) ...[
                    Text('Sorduğunda yemek (neden yediğin dahil), kilo, su, adım, uyku, alışkanlık kayıtların ve yazdığın notların özeti cevap için Google\'a gönderilir. '
                        'Adın, fotoğrafların ve e-postan gitmez.', style: ts(16.5, color: c.mute)),
                    const SizedBox(height: 18),
                    Btn('Tamam, sorabilirim', onTap: () => store.change(() => store.askOk = true)),
                  ] else ...[
                    Text('Sadece senin kayıtlarına bakar. Kayıtta yoksa uydurmaz, yok der. Doktor yerine geçmez.', style: ts(16, color: c.mute)),
                    const SizedBox(height: 18),
                    if (talk.isEmpty) for (final q in ideas) InfoRow(q, '', onTap: () => _ask(q)),
                    for (final (q, r) in talk) ...[
                      Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          margin: const EdgeInsets.only(left: 50, top: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                          decoration: BoxDecoration(color: c.solid, borderRadius: BorderRadius.circular(22)),
                          child: Text(q, style: ts(16, w: 650, color: c.onSolid)),
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (r == null)
                        Row(children: [const LiquidH(size: 32, level: .6), const SizedBox(width: 10), Text('Kayıtlarına bakıyor', style: ts(16, color: c.mute))])
                      else
                        SelectableText(r, style: ts(17, w: 550, h: 1.5)),
                      const SizedBox(height: 14),
                    ],
                    if (error != null) Text(error!, style: ts(15.5, w: 650, color: c.slipText)),
                  ],
                ]),
              ),
              if (ready)
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 6, 16, keys > 0 ? keys + 10 : pad.bottom + 12),
                  child: Row(children: [
                    Expanded(child: TextField(controller: input, textInputAction: TextInputAction.send, onSubmitted: _ask, onChanged: (_) => setState(() {}), maxLength: 300,
                        maxLengthEnforcement: MaxLengthEnforcement.enforced, style: ts(16.5), decoration: field('Sorunu yaz').copyWith(fillColor: c.card, counterText: ''))),
                    const SizedBox(width: 8),
                    IconBtn(Icons.arrow_upward_rounded, 'Sor', size: 54, bg: c.solid, fg: c.onSolid, onTap: busy || input.text.trim().isEmpty ? null : () => _ask(input.text)),
                  ]),
                ),
            ]),
          );
        },
      );
}
