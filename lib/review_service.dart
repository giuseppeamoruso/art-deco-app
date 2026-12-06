import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Chiede al cliente di valutare l'app (popup ufficiale di Play Store /
/// App Store) dopo che ha fatto almeno 2 appuntamenti.
///
/// Né Google né Apple dicono se l'utente ha lasciato la recensione, e il
/// sistema decide da solo se mostrare davvero il popup (ha un limite di
/// volte all'anno). Per non disturbare lo chiediamo al massimo 2 volte per
/// dispositivo: dopo il 2° appuntamento e, se serve, dopo altri 4.
class ReviewService {
  static const int _appuntamentiMinimi = 2;
  static const int _appuntamentiTraRichieste = 4;
  static const int _richiesteMassime = 2;

  static const String _kRichieste = 'review_richieste';
  static const String _kUltimoConteggio = 'review_ultimo_conteggio';

  static bool _giaControllatoInSessione = false;

  static Future<void> forseChiediRecensione(String firebaseUid) async {
    if (_giaControllatoInSessione) return;
    _giaControllatoInSessione = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      final richieste = prefs.getInt(_kRichieste) ?? 0;
      if (richieste >= _richiesteMassime) return;

      final fatti = await _appuntamentiFatti(firebaseUid);
      if (fatti < _appuntamentiMinimi) return;

      final ultimo = prefs.getInt(_kUltimoConteggio) ?? 0;
      if (richieste > 0 && fatti < ultimo + _appuntamentiTraRichieste) return;

      final review = InAppReview.instance;
      if (!await review.isAvailable()) return;

      await review.requestReview();
      await prefs.setInt(_kRichieste, richieste + 1);
      await prefs.setInt(_kUltimoConteggio, fatti);
    } catch (e) {
      print('⚠️ Richiesta recensione non riuscita: $e');
    }
  }

  /// Appuntamenti già passati (data < oggi) del cliente.
  static Future<int> _appuntamentiFatti(String firebaseUid) async {
    final supabase = Supabase.instance.client;
    final utente = await supabase
        .from('USERS')
        .select('id')
        .eq('uid', firebaseUid)
        .limit(1)
        .maybeSingle();
    if (utente == null) return 0;

    final oggi = DateTime.now();
    final oggiStr =
        '${oggi.year}-${oggi.month.toString().padLeft(2, '0')}-${oggi.day.toString().padLeft(2, '0')}';

    final res = await supabase
        .from('APPUNTAMENTI')
        .select('id')
        .eq('user_id', utente['id'])
        .lt('data', oggiStr)
        .isFilter('deleted_at', null)
        .count(CountOption.exact);
    return res.count;
  }
}
