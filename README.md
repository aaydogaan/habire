# Habire

Kilo hedefi için kişisel iPhone uygulaması (Flutter). Kayıt telefonda durur, hesap açılırsa Supabase'e de yedeklenir.

## Windows'ta çalıştırma
    flutter run -d chrome

## Mac'te iPhone'a kurma
1. App Store'dan Xcode'u kur, bir kez aç. CocoaPods kur (`brew install cocoapods`). Projeyi indir.
2. Sürümüne bak: `xcodebuild -version`
   - **Xcode 26 ve altı:** proje Flutter 3.29.1 ile yazıldı ve sınandı, aynısını kur:
     `git clone -b 3.29.1 https://github.com/flutter/flutter.git ~/flutter` ve `export PATH="$HOME/flutter/bin:$PATH"`
   - **Xcode 27 ve üstü:** Flutter'ın güncel kararlı sürümünü kur (en az 3.41) ve proje klasöründe bir kez
     `bash tool/mac/xcode27.sh` çalıştır. Yapılmazsa uygulama açılışta kapanır. Bu yol henüz denenmedi.
3. Klasörde `flutter pub get`, sonra `open ios/Runner.xcworkspace`. Runner > Signing & Capabilities altında kendi takımını seç.
   Bundle ID (`com.habireapp.habire`) alınmışsa değiştir. HealthKit listede görünmeli.
4. iPhone'u kabloyla bağla, "Güven" de. Ayarlar > Gizlilik ve Güvenlik > Geliştirici Modu'nu aç.
5. `flutter run --release`. TestFlight için `flutter build ipa`.
6. Uygulamada "Kaydım var" ile giriş yap. Gemini anahtarını Ayarlar'a yapıştır, "Hatırlat"ı aç.

## Mac'te güncelleme
Proje klasöründe `git pull`, sonra `flutter pub get` ve `flutter run --release`. Telefondaki kayıt silinmez.

## Android'de deneme
    flutter emulators --launch habire_test
    flutter run --release
Android sadece deneme içindir. Orada çizim motoru Skia'ya alındı (Flutter 3.29'un Impeller/OpenGLES motoru emülatörde çöküyor).

## Supabase bulut kaydı
Proje kurulu: `habire` (Frankfurt, ücretsiz plan). Adres ve yayımlanabilir anahtar `lib/core/cloud_config.dart` içinde; bu anahtar gizli değildir, veriyi satır güvenliği korur. Şema: `supabase/kurulum.sql`.
Kullanım: Profil > dişli > Bulut kaydı. Yeni telefonda karşılamadaki "Kaydım var" ile giriş yapılınca kayıt geri gelir. Fotoğraflar kapalı `ogun` alanındadır. Günlük kopyalar `backup_days`, büyük silmelerden önceki haller `backup_safe` tablosundadır; uygulamada Bulut kaydı > Eski bir güne dön.
Ücretsiz proje bir hafta hiç kullanılmazsa uyutulur, panelden geri açılır. Kayıt her zaman telefonda da durur.

## Gemini
Anahtar koda yazılmaz. Uygulamada Profil > dişli > Gemini ekranına yapıştırılır, iOS Anahtar Zinciri'nde saklanır.

## Yapı
- `lib/core`: kalori hesabı, yemek tanıma ve arama, kayıt, Gemini, Open Food Facts, adımlar
- `lib/ui`: ekranlar. `shaders/h.frag`: içi sıvı dolan logo
- `assets/foods.json`: besin veritabanı. Düzeltmek için `tool/foods` içindeki .txt dosyaları, sonra orada
  `python -I build.py` ve `python -I validate.py --publish`
- `assets/meals`: öğün kartı görselleri (`kahvalti.webp`, `ogle.webp`, `aksam.webp`, `ara.webp`, dikey 3:4)
- `tool/brand`: logodan simge üretimi (`make.py`), vektör H ve yazı logosu (`vector.py`, çıktısı `lib/ui/logo_paths.dart`)
- `lib/core/journey.dart`: ilerleme ve hedef tahmini, `report.dart`: haftalık rapor, `pdf.dart`: raporun PDF'i,
  `habits.dart`: su ve alışkanlıklar, `facts.dart`: "Kayıtlarına sor" için özet
- `lib/core/walk.dart`: adımdan yol ve kalori, `patterns.dart`: profildeki örüntüler, `lib/ui/road.dart`: Gidişat'taki yol, `steps_page.dart`: adımlar
- `lib/ui/body_photos.dart`: gelişim fotoğrafları, `routine.dart`: günlük düzen, `voice.dart`: sesle ekleme, `chat.dart`: kayda soru
- `lib/core/stats.dart`: profil istatistikleri, `lib/core/reminders.dart`: tartı bildirimleri

## Kaynaklar
U.S. Department of Agriculture, Agricultural Research Service. FoodData Central. fdc.nal.usda.gov
Ürün verileri: © Open Food Facts katkıcıları (openfoodfacts.org), ODbL 1.0. Yazı tipi: Manrope (OFL).
