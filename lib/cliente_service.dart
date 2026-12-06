import 'package:supabase_flutter/supabase_flutter.dart';

/// Operazioni sul cliente che riguardano l'abbinamento con i dati creati
/// dall'admin.
class ClienteService {
  /// Collega al cliente registrato gli appuntamenti che l'admin ha creato per
  /// il suo numero di telefono (su un cliente "segnaposto").
  ///
  /// La logica è nel database (funzione collega_appuntamenti_admin): confronta
  /// i numeri ripuliti da spazi e prefisso +39, ignora numeri finti come
  /// 0000000000 e non fa nulla se il numero appartiene a più clienti
  /// registrati. È sicura da chiamare più volte: se non c'è niente da
  /// collegare non succede nulla.
  static Future<void> collegaAppuntamentiAdmin(String firebaseUid) async {
    try {
      final spostati = await Supabase.instance.client.rpc(
        'collega_appuntamenti_admin',
        params: {'p_uid': firebaseUid},
      );
      if (spostati is int && spostati > 0) {
        print('🔗 Collegati $spostati appuntamenti creati dall\'admin');
      }
    } catch (e) {
      print('⚠️ Collegamento appuntamenti admin non riuscito: $e');
    }
  }

  /// Id del cliente da usare quando l'admin prenota per un numero di
  /// telefono: prima il cliente registrato, poi un eventuale segnaposto già
  /// esistente. Null se non c'è nessuno (o se il numero non è utilizzabile).
  static Future<int?> trovaClientePerTelefono(String telefono) async {
    try {
      final id = await Supabase.instance.client.rpc(
        'trova_cliente_per_telefono',
        params: {'p_tel': telefono},
      );
      return id is int ? id : null;
    } catch (e) {
      print('⚠️ Ricerca cliente per telefono non riuscita: $e');
      return null;
    }
  }
}
