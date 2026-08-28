import 'dart:async';

import 'package:agent_harness_core/agent_harness_core.dart';

class MockModelProvider implements ModelProvider {
  const MockModelProvider();

  @override
  Stream<ModelEvent> complete(
    ModelRequest request, {
    CancellationToken? cancellationToken,
  }) async* {
    final userMessage = request.messages
        .where((m) => m.role == ModelMessageRole.user)
        .map((m) => m.content)
        .lastOrNull;

    final responseText = _getResponse(userMessage ?? '');

    for (final chunk in responseText.split(' ')) {
      if (cancellationToken?.isCancelled ?? false) return;
      yield ModelTextDelta('$chunk ');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    yield const ModelStreamDone(finishReason: 'stop');
  }

  String _getResponse(String input) {
    final lower = input.toLowerCase();

    if (_matches(lower, ['harcadım', 'toplam harcama', 'bu ay ne kadar'])) {
      return 'Bu ay toplam ₺12,450 harcadınız. En yüksek kategoriniz Kira (₺3,500). '
          'Elektrik ve Doğalgaz faturalarınız geçen aya göre %15 artmış. '
          'Bütçenizin %65\'ini kullandınız.';
    }

    if (_matches(lower, ['iptal', 'abonelik iptal', 'iptal etmeli'])) {
      return 'Spotify (₺99/ay) en düşük kullanım oranına sahip aboneliğiniz. '
          'Netflix ise aktif olarak kullandığınız için kalabilir. '
          'Spotify\'ı iptal ederseniz yılda ₺1,188 tasarruf edebilirsiniz.';
    }

    if (_matches(lower, [
      'tasarruf',
      'öneri',
      'önerileri ver',
      'para biriktir',
    ])) {
      return '3 tasarruf önerisi:\n'
          '1) Faturalarınızı otomatik ödemeye alın — gecikme cezasından kurtulursunuz.\n'
          '2) İnternet paketinizi yeniden değerlendirin — daha uygun alternatifler mevcut.\n'
          '3) Market harcamalarınızı %20 azaltabilirsiniz.';
    }

    if (_matches(lower, ['bütçe', 'bütçem iyi', 'bütçem nasıl'])) {
      return 'Bütçenizin %65\'ini kullandınız. Kalan 12 gün için günlük ₺450 harcayabilirsiniz. '
          'Bu tempoyle ay sonunu rahatlıkla görebilirsiniz. '
          'Elektrik bütçenizi aşma riskiniz var, dikkatli olun.';
    }

    if (_matches(lower, ['ödeme', 'ödemelerim', 'ne zaman'])) {
      return 'Bu hafta 2 fatura vadesi geliyor:\n'
          '• Netflix — ₺229 (3 Ağustos)\n'
          '• İSKİ — ₺156 (5 Ağustos)\n'
          'Toplam ₺385 ödeme yapmanız gerekiyor.';
    }

    if (_matches(lower, ['fatura', 'faturalarım', 'fatura özeti'])) {
      return 'Aktif 8 faturanız var. Toplam ₺8,282 tutarında.\n'
          '• 2 fatura gecikmiş\n'
          '• 3 fatura bekliyor\n'
          '• 3 fatura ödendi';
    }

    if (_matches(lower, ['kategor', 'dağılım', 'hangi kategori'])) {
      return 'Harcama dağılımınız:\n'
          '• Kira: %42\n'
          '• Elektrik: %15\n'
          '• Doğalgaz: %12\n'
          '• İnternet: %8\n'
          '• Eğlence: %7\n'
          '• Diğer: %16\n\n'
          'Kira en büyük harcama kaleminiz.';
    }

    if (_matches(lower, ['abonelik', 'aboneliklerim'])) {
      return 'Aktif 4 aboneliğiniz var:\n'
          '• Netflix — ₺229/ay\n'
          '• Spotify — ₺99/ay\n'
          '• YouTube Premium — ₺57/ay\n'
          '• Cloudflare — ₺450/ay\n'
          'Toplam aylık: ₺835';
    }

    if (_matches(lower, ['merhaba', 'selam', 'hey'])) {
      return 'Merhaba! Ben BillFlow yapay zeka asistanınızım. '
          'Faturalarınız, abonelikleriniz ve bütçeniz hakkında sorularınızı yanıtlayabilirim. '
          'Size nasıl yardımcı olabilirim?';
    }

    if (_matches(lower, ['teşekkür', 'sağol', 'eyvallah'])) {
      return 'Rica ederim! Başka bir sorunuz olursa yardımcı olmaktan mutluluk duyarım.';
    }

    if (_matches(lower, ['soru sor', 'soru paylaş', 'sen ne düşün'])) {
      return 'Tabii, size bazı sorular yöneltebilirim:\n'
          '• Bütçenizi her ay düzenli olarak takip ediyor musunuz?\n'
          '• Aboneliklerinizi düzenli gözden geçiriyor musunuz?\n'
          '• Acil durum fonunuz hazır mı?\n\n'
          'Bu konularda konuşmak isterseniz yanıtlayabilirim.';
    }

    if (_matches(lower, ['analiz', 'analiz et', 'değerlendir', 'incele'])) {
      return 'Finansal durumunuzu analiz edebilmem için fatura ve abonelik verilerinizi inceledim. '
          'Bütçenizin %65\'ini kullanmışsınız. Gecikmiş fatura bulunmuyor — bu iyi bir durum. '
          'Abonelik giderleriniz aylık gelirinizin yaklaşık %12\'sini oluşturuyor.';
    }

    if (_matches(lower, ['özet', 'özetle', 'kısaca'])) {
      return 'Kısa özet:\n'
          '• 8 aktif fatura, toplam ₺8,282\n'
          '• 4 aktif abonelik, aylık ₺835\n'
          '• Bütçe kullanımı: %65\n'
          '• Gecikmiş fatura: Yok\n'
          '• Tasarruf oranı: %35';
    }

    if (_matches(lower, ['karşılaştır', 'fark', 'hangisi ucuz'])) {
      return 'Abonelik karşılaştırması:\n'
          '• Netflix (₺229/ay) — en pahalı, ama aktif kullanıyorsunuz\n'
          '• Spotify (₺99/ay) — en az kullandığınız, iptal edilebilir\n'
          '• YouTube Premium (₺57/ay) — makul fiyat\n'
          '• Cloudflare (₺450/ay) — iş amaçlı, gerekli\n\n'
          'Spotify\'ı iptal ederseniz yılda ₺1,188 tasarruf edebilirsiniz.';
    }

    if (_matches(lower, ['gelecek', 'ilerisi', 'plan', 'tahmin'])) {
      return 'Önümüzdeki 30 gün için tahmin:\n'
          '• 5 fatura vadesi dolacak\n'
          '• Toplam tahmini harcama: ₺15,200\n'
          '• Bütçe aşımı riski: Orta\n\n'
          'Özellikle elektrik faturasında artış bekleniyor.';
    }

    if (_matches(lower, ['risk', 'tehlike', 'dikkat', 'uyarı'])) {
      return 'Mevcut riskler:\n'
          '• Elektrik bütçesini aşma riskiniz var (kullanım %85)\n'
          '• Doğalgaz faturası geçen aya göre %15 yükseldi\n'
          '• Kredi kartı borcunuz artıyor\n\n'
          'Bu konularda dikkatli olmanızı öneririm.';
    }

    if (_matches(lower, ['nasıl', 'ne yap', 'ne yapmalıyım', 'tavsiye'])) {
      return 'Genel finansal tavsiyeler:\n'
          '1) Her ay bütçenizi gözden geçirin\n'
          '2) Giderlerinizi kategorilere ayırın\n'
          '3) Acil durum fonu oluşturun\n'
          '4) Aboneliklerinizi düzenli kontrol edin\n'
          '5) Faturaları otomatik ödemeye alın\n\n'
          'Detaylı bilgi isterseniz sorabilirsiniz.';
    }

    if (_matches(lower, ['teşekkür', 'sağol', 'eyvallah', 'güzel'])) {
      return 'Rica ederim! Başka bir sorunuz olursa yardımcı olmaktan mutluluk duyarım.';
    }

    return 'Şu anda sadece finansal konularda yardımcı olabilirim. '
        'Faturalarınız, abonelikleriniz veya bütçeniz hakkında sorularınızı yanıtlayabilirim. '
        'Örneğin "Bu ay ne kadar harcadım?", "Aboneliklerimi listele" veya "Bütçem nasıl?" diye sorabilirsiniz.';
  }

  bool _matches(String input, List<String> keywords) {
    return keywords.any((kw) => input.contains(kw));
  }
}
