# BillFlow — Bill & Subscription Management Dashboard

BillFlow, Flutter ile yazılmış Firestore destekli bir fatura, abonelik, ödeme ve bütçe yönetim panelidir. Arayüz Türkçe ve para birimi ₺'dir; web, mobil ve masaüstünde çalışır. Kullanıcılar faturalarını ve aboneliklerini takip eder, ödeme planlar, bütçe hedefleri koyar, rapor/grafik görür ve isteğe bağlı AI asistandan yardım alır.

## Özellikler

- **Kimlik doğrulama:** E-posta/şifre ile giriş ve kayıt; web'de Google ile giriş (`signInWithPopup`). Oturum yoksa tüm rotalar `/login`'e yönlendirilir.
- **Geliştirici girişi:** Giriş ekranındaki demo hesapla (`dev@billflow.com` / `dev123456`) hesap yoksa oluşturulur, kullanıcının eski verisi temizlenir (`clearUserData`) ve demo veri yüklenir (`seedDemoData`).
- **Dashboard:** 4 metrik kartı, ödeme trend grafiği, bütçe kullanım kartı ve AI içgörü kartı.
- **Faturalar:** Fatura ekleme, "Tümü / Vadesi Yaklaşan / Ödendi / Gecikmiş" filtre çubuğu, otomatik ödeme (autopay) ve tekrarlama alanları.
- **Abonelikler:** Katalogdan öneri/ekleme, abonelik formu ve liste.
- **Ödemeler:** Takvim görünümü, planlı ödeme formu ve ödeme işleme.
- **Bütçe:** Bütçe hesaplayıcı, uygulanabilir öneri kartı ve `fl_chart` grafiği.
- **Raporlar:** Dönem seçici (bu ay, son 3 ay, son 6 ay, bu yıl, geçen yıl, özel aralık) ile grafikler.
- **AI Asistan:** OpenRouter üzerinden sohbet; istemci API anahtarı taşımaz, kimliği doğrulanmış `openRouterProxy` Cloud Function'ına gider. Varsayılan model `deepseek/deepseek-v4-flash-0731`'dir; debug derlemesinde otomatik olarak Firebase Functions emülatörüne bağlanır.
- **Ayarlar:** Hesaplar, Entegrasyonlar (banka/abonelik kataloğu, Firestore'da kullanıcıya özel), Bildirimler, Profil ve Güvenlik (şifre değiştirme).
- **Güvenlik:** Firestore kurallarında tüm kullanıcı belgeleri `ownerIs(userId)` ile izole edilir (`firestore.rules`).
- **Sunucu tarafı (Cloud Functions):**
  - `onUserCreated` — yeni kullanıcı için varsayılan kategorileri ve demo faturaları oluşturur.
  - `aiChat` — callable AI sohbet fonksiyonu.
  - `openRouterProxy` — yalnızca izin verilen yolları (`/chat/completions`, `/responses`, `/models`) ve gövde alanlarını kabul eden, istek başına bütçe sınırı olan, API anahtarını yalnızca sunucu ortamında tutan proxy.

## Ekranlar ve Rotalar

| Ekran | Dosya | Rota |
|---|---|---|
| Giriş / Kayıt | `features/auth/screens/login_screen.dart`, `signup_screen.dart` | `/login`, `/signup` |
| Dashboard | `features/dashboard/screens/dashboard_screen.dart` | `/dashboard` |
| Faturalar | `features/bills/screens/bills_screen.dart` | `/bills` |
| Abonelikler | `features/subscriptions/screens/subscriptions_screen.dart` | `/subscriptions` |
| Ödemeler | `features/payments/screens/payments_screen.dart` | `/payments` |
| Bütçe | `features/budget/screens/budget_screen.dart` | `/budget` |
| Raporlar | `features/reports/screens/reports_screen.dart` | `/reports` |
| AI Asistan | `features/ai_assistant/screens/ai_assistant_screen.dart` | `/ai-assistant` |
| Hesap ayarları | `features/settings/screens/accounts_screen.dart` | `/settings/accounts` |
| Entegrasyonlar | `features/settings/screens/integrations_screen.dart` | `/settings/integrations` |
| Bildirimler | `features/settings/screens/notifications_screen.dart` | `/settings/notifications` |
| Güvenlik | `features/settings/screens/security_screen.dart` | `/settings/security` |
| Profil | `features/settings/screens/profile_screen.dart` | `/settings/profile` |

UI kabuğu `lib/layout/app_shell.dart` içindedir; sayfalar bu kabuk içinde `go_router` ile açılır.

## Mimari

```
lib/
├── main.dart, app.dart          # Firebase başlatma, ProviderScope, router
├── firebase_options.dart
├── core/                        # tema, renkler, ikonlar, widget'lar
├── layout/app_shell.dart        # navigasyon kabuğu
├── features/<feature>/          # auth, dashboard, bills, subscriptions, payments, budget,
│                                # reports, ai_assistant, settings (screens/widgets/controller)
└── shared/
    ├── models/                  # Bill, Subscription, Payment, Budget, Account, Integration, Category, User
    ├── providers/               # Riverpod provider'ları (Firestore akışları + actions)
    ├── repositories/            # account, integration, profile
    └── services/                # AI istemcisi, OpenRouter taşıma katmanı, banka senkronu (mock),
                                 # güvenlik, kullanıcı verisi temizleme, tercih deposu
functions/                       # TypeScript Cloud Functions (nodejs 22)
├── src/index.ts                 # onUserCreated, aiChat, openRouterProxy
├── src/open_router_proxy.ts     # whitelist + bütçe limitli proxy
└── src/test/open_router_proxy.test.ts
```

- **Durum yönetimi:** `flutter_riverpod`; veri `firebase_auth`, `cloud_firestore`, `cloud_functions`.
- **Yönlendirme:** `go_router` (`lib/core/router/app_router.dart`).
- **UI:** `shadcn_flutter`, `fl_chart`, `table_calendar`, `google_fonts`, `gpt_markdown`.
- **Yerel tercihler:** `shared_preferences`.
- **Firebase projesi:** `billflow-a2592` (`.firebaserc`, `firebase.json`: Firestore kuralları/indeksleri, hosting `build/web`, functions, emülatörler: auth 9099, firestore 8080, functions 5001).

### Önemli bağımlılıklar

| Paket | Sürüm | Kullanım |
|---|---|---|
| `flutter_riverpod` | ^2.6.1 | Durum yönetimi |
| `go_router` | ^14.8.1 | Rotalama |
| `firebase_core`, `firebase_auth`, `cloud_firestore` | ^3.12.1 / ^5.5.4 / ^5.6.5 | Kimlik ve veri |
| `cloud_functions` | ^5.6.2 | AI proxy çağrıları |
| `google_sign_in` | ^6.2.2 | Google girişi |
| `fl_chart` | ^0.70.2 | Grafikler |
| `table_calendar` | ^3.2.0 | Ödeme takvimi |
| `shadcn_flutter` | ^0.0.53 | UI bileşenleri |
| `http`, `intl`, `shared_preferences`, `gpt_markdown` | — | Yardımcılar |
| `agent_harness_core` / `_models` / `_database` / `_flutter` / `_workflows` | git bağımlılığı (sabit ref `b1b7c184`) | AI asistan / ajan altyapısı |

## Kurulum ve Çalıştırma

Gereksinimler: Flutter SDK (Dart `^3.12.2`), Firebase CLI, Node.js 22 (fonksiyonlar için).

> **Not:** `pubspec.yaml` içindeki `agent_harness_*` bağımlılıkları `https://github.com/YagizBulat-dev/agent_harness.git` deposuna `git:` bağımlılığı olarak sabitlenmiştir (`path: packages/agent_harness_*`, `ref: b1b7c1840f1e5e22c2e863520b557cdff23dad2c` — `feat/flutter-support` dalı). Böylece proje kardeş dizin kurulumu gerektirmez; `flutter pub get` paketleri otomatik indirir (git kurulu olmalıdır).

```bash
flutter pub get
flutter run -d chrome
```

AI için yapılandırma:

- Üretim: `openRouterProxy` dağıtılır ve `OPENROUTER_API_KEY` Firebase Functions ortam değişkeni / Secret Manager'da tanımlanır (`functions/.env.example`). İstemci proxy tabanı `--dart-define=BILLFLOW_AI_PROXY_URL=https://<bölge>-<proje>.cloudfunctions.net` ile değiştirilebilir (varsayılan: `https://us-central1-billflow-a2592.cloudfunctions.net`).
- Yerel geliştirme: debug derlemesinde `BILLFLOW_USE_EMULATOR` otomatik açıktır; emülatör adresi `http://127.0.0.1:5001/billflow-a2592/us-central1`. Proxy kapatılır ve istemci doğrudan çağıracaksa `--dart-define=OPENROUTER_API_KEY=...` gerekir (önerilmez).
- Kuralları/indeksleri dağıtmak için: `firebase deploy --only firestore:rules,firestore:indexes`
- Fonksiyonları dağıtmak için: `firebase deploy --only functions`

### Fonksiyonlar

```bash
cd functions
npm install
npm test        # TypeScript derleme + open_router_proxy testleri (node --test)
npm run deploy
```

### Uygulama testleri

```bash
flutter analyze
flutter test    # 18 test dosyası (model, provider, ekran, kural ve widget testleri)
```

## Bilinen Sorunlar / Notlar

- **Eksik/iskelet ekranlar ve başarısız testler:** `AccountsScreen`, `IntegrationsScreen`, `NotificationsScreen` ve `BudgetUsageCard` şu an testlerin beklediği özelliklerin yalnızca bir kısmını içerir (hesap/entegrasyon CRUD, bildirim tercih listesi, bütçe kullanım halkası vb.). Bu yüzden `accounts_screen_test`, `budget_usage_card_test`, `integrations_screen_test` ve `notifications_screen_test` dosyalarındaki 22 test başarısız olur; `flutter analyze` hata vermez (yalnızca uyarı/bilgi).
- **Banka senkronu:** `BankSyncService` sabit/mock fatura listesi döndürür; gerçek banka entegrasyonu yoktur.
- **Demo girişi:** `dev@billflow.com` / `dev123456` kodu içinde sabittir; üretim ortamında devre dışı bırakılmalıdır.
- **AI:** İstemci doğrudan OpenRouter'a yalnızca proxy kapatıldığında gider (geliştirme amaçlı); varsayılan ve önerilen yol proxy'dir.
