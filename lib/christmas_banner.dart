import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Banner natalizio della home cliente (1 dicembre – 6 gennaio).
///
/// Leggero: nessuna immagine o libreria esterna, la neve è disegnata con un
/// CustomPainter (pochi fiocchi, un solo AnimationController) dentro un
/// RepaintBoundary. Se il telefono ha le animazioni disattivate la neve resta
/// ferma. Toccandolo si aprono gli "Orari delle feste" presi da
/// orari_eccezioni (chiusure, orari ridotti, aperture straordinarie).
class ChristmasBanner extends StatefulWidget {
  const ChristmasBanner({super.key});

  /// true nel periodo natalizio.
  static bool isActive([DateTime? now]) {
    final d = now ?? DateTime.now();
    return d.month == 12 || (d.month == 1 && d.day <= 6);
  }

  @override
  State<ChristmasBanner> createState() => _ChristmasBannerState();
}

class _ChristmasBannerState extends State<ChristmasBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_Flake> _flakes;

  @override
  void initState() {
    super.initState();
    final rnd = math.Random(7);
    _flakes = List.generate(
      22,
      (_) => _Flake(
        x: rnd.nextDouble(),
        y: rnd.nextDouble(),
        radius: 0.8 + rnd.nextDouble() * 1.4,
        speed: 1 + rnd.nextInt(2), // giri interi per ciclo: niente salti a fine animazione
        drift: rnd.nextDouble() * math.pi * 2,
      ),
    );
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Rispetta "rimuovi animazioni" del sistema
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  ({String emoji, String titolo, String sottotitolo}) _messaggio() {
    final d = DateTime.now();
    if (d.month == 12 && d.day >= 24 && d.day <= 26) {
      return (emoji: '🎄', titolo: 'Buon Natale!', sottotitolo: 'Auguri da Art Decò');
    }
    if ((d.month == 12 && d.day == 31) || d.month == 1) {
      return (emoji: '🥂', titolo: 'Buon Anno!', sottotitolo: 'Auguri da Art Decò ✨');
    }
    return (emoji: '🎄', titolo: 'Buone Feste!', sottotitolo: 'Prenota per le feste ✨');
  }

  @override
  Widget build(BuildContext context) {
    final m = _messaggio();
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _mostraOrariFeste(context),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF8E1B1B), Color(0xFF1B5E20)],
            ),
            border: Border.all(color: const Color(0x55D4AF37)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _SnowPainter(_controller, _flakes),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Text(m.emoji, style: const TextStyle(fontSize: 30)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              m.titolo,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              m.sottotitolo,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white70, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.schedule, color: Colors.white, size: 14),
                            SizedBox(width: 4),
                            Text('Orari feste', style: TextStyle(color: Colors.white, fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────────── Orari delle feste ───────────────────────

  static const _giorni = ['', 'Lunedì', 'Martedì', 'Mercoledì', 'Giovedì', 'Venerdì', 'Sabato', 'Domenica'];
  static const _mesi = ['', 'gennaio', 'febbraio', 'marzo', 'aprile', 'maggio', 'giugno', 'luglio', 'agosto',
    'settembre', 'ottobre', 'novembre', 'dicembre'];

  String _iso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _hhmm(dynamic t) => t == null ? '' : (t as String).substring(0, 5);

  String _descrizione(Map<String, dynamic> e) {
    if (e['tipo'] == 'chiuso') return 'Chiuso';
    final turni = <String>[];
    if (e['orario_apertura_mattina'] != null) {
      turni.add('${_hhmm(e['orario_apertura_mattina'])}–${_hhmm(e['orario_chiusura_mattina'])}');
    }
    if (e['orario_apertura_pomeriggio'] != null) {
      turni.add('${_hhmm(e['orario_apertura_pomeriggio'])}–${_hhmm(e['orario_chiusura_pomeriggio'])}');
    }
    final orari = turni.isEmpty ? 'Orario speciale' : turni.join(' / ');
    return e['tipo'] == 'apertura_speciale' ? 'Apertura straordinaria · $orari' : orari;
  }

  Future<void> _mostraOrariFeste(BuildContext context) async {
    final oggi = DateTime.now();
    // Fino al 10 gennaio della stagione in corso
    final fine = DateTime(oggi.month == 12 ? oggi.year + 1 : oggi.year, 1, 10);

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Text('🎄', style: TextStyle(fontSize: 22)),
                  SizedBox(width: 8),
                  Text(
                    'Orari delle feste',
                    style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Negli altri giorni valgono gli orari abituali.',
                style: TextStyle(color: Colors.white54, fontSize: 13),
              ),
              const SizedBox(height: 14),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: Supabase.instance.client
                    .from('orari_eccezioni')
                    .select()
                    .gte('data', _iso(oggi))
                    .lte('data', _iso(fine))
                    .order('data', ascending: true)
                    .then((r) => List<Map<String, dynamic>>.from(r)),
                builder: (ctx, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final righe = snap.data ?? [];
                  if (snap.hasError || righe.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Nessuna variazione: siamo aperti con gli orari abituali.',
                        style: TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                    );
                  }
                  return ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.5),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: righe.length,
                      separatorBuilder: (_, __) => const Divider(color: Colors.white12, height: 1),
                      itemBuilder: (_, i) {
                        final e = righe[i];
                        final d = DateTime.parse(e['data']);
                        final chiuso = e['tipo'] == 'chiuso';
                        final speciale = e['tipo'] == 'apertura_speciale';
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                chiuso ? Icons.block : (speciale ? Icons.event_available : Icons.schedule),
                                size: 20,
                                color: chiuso
                                    ? Colors.redAccent
                                    : (speciale ? Colors.tealAccent : Colors.amber),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${_giorni[d.weekday]} ${d.day} ${_mesi[d.month]}',
                                      style: const TextStyle(
                                          color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _descrizione(e),
                                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Flake {
  _Flake({required this.x, required this.y, required this.radius, required this.speed, required this.drift});
  final double x; // 0..1
  final double y; // 0..1 (fase iniziale)
  final double radius;
  final int speed;
  final double drift;
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.animation, this.flakes) : super(repaint: animation);

  final Animation<double> animation;
  final List<_Flake> flakes;
  final Paint _paint = Paint()..color = const Color(0x73FFFFFF); // tenue: non disturba la lettura

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    for (final f in flakes) {
      final y = ((f.y + t * f.speed) % 1.0) * (size.height + 6) - 3;
      final x = (f.x * size.width) + math.sin(t * math.pi * 4 + f.drift) * 6;
      canvas.drawCircle(Offset(x, y), f.radius, _paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) => false;
}
