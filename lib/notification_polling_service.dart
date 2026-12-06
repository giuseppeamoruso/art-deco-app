import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'appointment_notification_service.dart';

class NotificationPollingService {
  static Timer? _pollingTimer;
  static bool _isPolling = false;

  /// Avvia il polling delle notifiche (ogni 30 secondi)
  static void startPolling() {
    if (_isPolling) {
      print('⚠️ Polling già attivo');
      return;
    }

    print('🔄 Avvio polling notifiche...');
    _isPolling = true;

    // Prima verifica immediata
    _checkNotifications();

    // Poi ogni 30 secondi
    _pollingTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      _checkNotifications();
    });
  }

  /// Ferma il polling
  static void stopPolling() {
    print('🛑 Stop polling notifiche');
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _isPolling = false;
  }

  /// Controlla se ci sono notifiche in coda
  static Future<void> _checkNotifications() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        print('👤 Nessun utente loggato, skip polling');
        return;
      }

      final supabase = Supabase.instance.client;

      // Recupera l'ID numerico dell'utente
      final userRecord = await supabase
          .from('USERS')
          .select('id')
          .eq('uid', user.uid)
          .maybeSingle();

      if (userRecord == null) {
        print('⚠️ Utente non trovato in Supabase');
        return;
      }

      final userId = userRecord['id'] as int;

      // Recupera notifiche non inviate
      final notifications = await supabase
          .from('notification_queue')
          .select()
          .eq('user_id', userId)
          .eq('sent', false)
          .order('created_at', ascending: true);

      if (notifications.isEmpty) {
        print('✅ Nessuna notifica in coda');
        return;
      }

      print('📬 Trovate ${notifications.length} notifiche da inviare');

      // Invia ogni notifica
      for (var notification in notifications) {
        // Notifiche rimaste in coda da più di 24 ore (app non aperta) sono
        // ormai superate: le segniamo come inviate senza mostrarle.
        // created_at è in UTC ma senza fuso orario: lo marchiamo come UTC
        final raw = notification['created_at']?.toString() ?? '';
        final createdAt = DateTime.tryParse(
            raw.isEmpty || raw.endsWith('Z') || raw.contains('+') ? raw : '${raw}Z');
        final scaduta = createdAt != null &&
            DateTime.now().toUtc().difference(createdAt.toUtc()) > const Duration(hours: 24);

        if (!scaduta) {
          final mostrata = await _sendLocalNotification(notification);
          // Se non è stato possibile mostrarla, la lasciamo in coda:
          // verrà ritentata al prossimo controllo invece di andare persa.
          if (!mostrata) continue;
        }

        // Marca come inviata
        await supabase
            .from('notification_queue')
            .update({
          'sent': true,
          'read': true,
        })
            .eq('id', notification['id']);

        print('✅ Notifica ${notification['id']} inviata e marcata come letta');
      }

    } catch (e) {
      print('❌ Errore polling notifiche: $e');
    }
  }

  /// Invia notifica locale. Ritorna true se è stata mostrata.
  static Future<bool> _sendLocalNotification(Map<String, dynamic> notification) async {
    try {
      final title = notification['title'] as String;
      final body = notification['body'] as String;
      final notificationId = notification['id'] as int;

      final ok = await AppointmentNotificationService.sendImmediateNotification(
        id: notificationId,
        title: title,
        body: body,
      );

      if (ok) print('📨 Notifica locale inviata: $title');
      return ok;
    } catch (e) {
      print('❌ Errore invio notifica locale: $e');
      return false;
    }
  }

  /// Forza controllo immediato (utile per debug)
  static Future<void> checkNow() async {
    print('🔍 Controllo forzato notifiche...');
    await _checkNotifications();
  }
}