# Nuovo Flusso Prenotazione + Fix Profilo — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Invertire l'ordine stylist/data-ora nel flusso prenotazione e includere il fix del validatore cognome nel profilo.

**Architecture:** Creare una nuova pagina `StylistSelectionPage` (lista tutti gli stylist senza filtro), modificare `DateTimeSelectionPage` per ricevere lo stylist scelto e filtrare gli slot solo per quello stylist, aggiornare la navigazione in `ServiceSelectionPage`.

**Tech Stack:** Flutter/Dart, Supabase (supabase_flutter), Firebase Auth

---

## File Map

| File | Azione |
|------|--------|
| `lib/service_selection_page.dart` | Modifica — cambia import e navigazione |
| `lib/stylist_selection_page.dart` | Crea — nuova pagina lista stylist |
| `lib/datetime_selection_page.dart` | Modifica — aggiungi selectedStylist, cambia logica slot, cambia navigazione |
| `lib/stylist_selection_page_final.dart` | Nessuna modifica — rimane ma non è più chiamata |

---

## Task 1: Modifica service_selection_page.dart

**Files:**
- Modify: `lib/service_selection_page.dart`

- [ ] **Step 1: Cambia import da DateTimeSelectionPage a StylistSelectionPage**

Riga 3, sostituire:
```dart
import 'datetime_selection_page.dart';
```
con:
```dart
import 'stylist_selection_page.dart';
```

- [ ] **Step 2: Cambia la navigazione in _navigateToDateTime**

Righe 101-117, sostituire:
```dart
void _navigateToDateTime() {
  if (_selectedServices.isEmpty) {
    _showErrorMessage('Seleziona almeno un servizio per continuare');
    return;
  }

  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (context) => DateTimeSelectionPage(
        section: widget.section,
        selectedServices: _selectedServices,
        totalDuration: _totalDuration,
        totalPrice: _totalPrice,
      ),
    ),
  );
}
```
con:
```dart
void _navigateToDateTime() {
  if (_selectedServices.isEmpty) {
    _showErrorMessage('Seleziona almeno un servizio per continuare');
    return;
  }

  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (context) => StylistSelectionPage(
        section: widget.section,
        selectedServices: _selectedServices,
        totalDuration: _totalDuration,
        totalPrice: _totalPrice,
      ),
    ),
  );
}
```

- [ ] **Step 3: Commit**
```bash
git add lib/service_selection_page.dart
git commit -m "feat: naviga a StylistSelectionPage dopo selezione servizi"
```

---

## Task 2: Crea lib/stylist_selection_page.dart

**Files:**
- Create: `lib/stylist_selection_page.dart`

- [ ] **Step 1: Crea il file completo**

```dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'datetime_selection_page.dart';

class StylistSelectionPage extends StatefulWidget {
  final String section;
  final List<Map<String, dynamic>> selectedServices;
  final Duration totalDuration;
  final double totalPrice;

  const StylistSelectionPage({
    super.key,
    required this.section,
    required this.selectedServices,
    required this.totalDuration,
    required this.totalPrice,
  });

  @override
  State<StylistSelectionPage> createState() => _StylistSelectionPageState();
}

class _StylistSelectionPageState extends State<StylistSelectionPage> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _stylists = [];

  @override
  void initState() {
    super.initState();
    _loadStylists();
  }

  Future<void> _loadStylists() async {
    setState(() => _isLoading = true);
    try {
      final supabase = Supabase.instance.client;
      final sessoId = widget.section == 'uomo' ? 1 : 2;

      final response = await supabase
          .from('STYLIST')
          .select('id, descrizione, STYLIST_SESSO_TAGLIO!inner(sesso_id)')
          .eq('STYLIST_SESSO_TAGLIO.sesso_id', sessoId)
          .isFilter('deleted_at', null);

      setState(() {
        _stylists = List<Map<String, dynamic>>.from(response);
        _isLoading = false;
      });
    } catch (e) {
      print('❌ Errore caricamento stylist: $e');
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Errore nel caricamento degli stylist'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _selectStylist(Map<String, dynamic> stylist) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => DateTimeSelectionPage(
          section: widget.section,
          selectedServices: widget.selectedServices,
          totalDuration: widget.totalDuration,
          totalPrice: widget.totalPrice,
          selectedStylist: stylist,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accentColor = widget.section == 'donna' ? Colors.pink : Colors.blue;

    return Scaffold(
      backgroundColor: const Color(0xFF1a1a1a),
      appBar: AppBar(
        backgroundColor: const Color(0xFF2d2d2d),
        elevation: 0,
        title: const Text(
          'Scegli il tuo Stylist',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator(color: Colors.white))
            : _stylists.isEmpty
                ? _buildEmptyState()
                : _buildStylistsList(accentColor),
      ),
    );
  }

  Widget _buildEmptyState() {
    return const Center(
      child: Text(
        'Nessuno stylist disponibile al momento.',
        style: TextStyle(color: Colors.white70, fontSize: 16),
        textAlign: TextAlign.center,
      ),
    );
  }

  Widget _buildStylistsList(Color accentColor) {
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: _stylists.length,
      itemBuilder: (context, index) {
        final stylist = _stylists[index];
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          child: InkWell(
            onTap: () => _selectStylist(stylist),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF2d2d2d),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.white.withOpacity(0.08),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: accentColor.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Icon(
                      Icons.person,
                      color: accentColor,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          stylist['descrizione'] ?? 'Stylist',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Seleziona per vedere le disponibilità',
                          style: TextStyle(
                            color: Colors.grey[400],
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_ios,
                    color: Colors.grey[600],
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
```

- [ ] **Step 2: Commit**
```bash
git add lib/stylist_selection_page.dart
git commit -m "feat: aggiungi StylistSelectionPage (lista tutti gli stylist)"
```

---

## Task 3: Modifica datetime_selection_page.dart

**Files:**
- Modify: `lib/datetime_selection_page.dart`

- [ ] **Step 1: Cambia import (riga 3)**

Da:
```dart
import 'stylist_selection_page_final.dart';
```
A:
```dart
import 'booking_confirmation_page.dart';
```

- [ ] **Step 2: Aggiungi parametro selectedStylist al costruttore**

Nella classe `DateTimeSelectionPage`, aggiungere `selectedStylist` ai parametri:
```dart
class DateTimeSelectionPage extends StatefulWidget {
  final String section;
  final List<Map<String, dynamic>> selectedServices;
  final Duration totalDuration;
  final double totalPrice;
  final Map<String, dynamic> selectedStylist;   // ← AGGIUNTO

  const DateTimeSelectionPage({
    super.key,
    required this.section,
    required this.selectedServices,
    required this.totalDuration,
    required this.totalPrice,
    required this.selectedStylist,              // ← AGGIUNTO
  });
```

- [ ] **Step 3: Modifica _checkAvailability per usare solo lo stylist scelto**

Trovare il metodo `_checkAvailability` (circa riga 157). Sostituire le righe che recuperano tutti gli stylist IDs:
```dart
// PRIMA - due query per ottenere tutti gli stylist del sesso
final stylistSessoResponse = await supabase
    .from('STYLIST_SESSO_TAGLIO')
    .select('stylist_id')
    .eq('sesso_id', sessoId);

List<int> stylistIds = stylistSessoResponse
    .map<int>((s) => s['stylist_id'] as int)
    .toList();

if (stylistIds.isEmpty) return [];

final validStylistsResponse = await supabase
    .from('STYLIST')
    .select('id')
    .inFilter('id', stylistIds)
    .isFilter('deleted_at', null);

List<int> validStylistIds = validStylistsResponse
    .map<int>((s) => s['id'] as int)
    .toList();

if (validStylistIds.isEmpty) return [];
```
Con:
```dart
// DOPO - usa direttamente lo stylist scelto
List<int> validStylistIds = [widget.selectedStylist['id'] as int];
```

- [ ] **Step 4: Modifica _isSlotAvailableWithAbsences — return finale**

Trovare le righe finali del metodo `_isSlotAvailableWithAbsences` (circa riga 370-373):
```dart
// PRIMA
int availableStylistCount = allStylistIds.length - unavailableStylistIds.length;
return availableStylistCount > 0;
```
Con:
```dart
// DOPO
return !unavailableStylistIds.contains(widget.selectedStylist['id'] as int);
```

- [ ] **Step 5: Rinomina _navigateToStylistSelection e cambia navigazione**

Trovare il metodo `_navigateToStylistSelection` (circa riga 507):
```dart
// PRIMA
void _navigateToStylistSelection() {
  if (_selectedTimeSlot == null) {
    _showErrorMessage('Seleziona un orario per continuare');
    return;
  }

  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (context) => StylistSelectionPageFinal(
        section: widget.section,
        selectedServices: widget.selectedServices,
        totalDuration: widget.totalDuration,
        totalPrice: widget.totalPrice,
        selectedDate: _selectedDate,
        selectedTimeSlot: _selectedTimeSlot!,
      ),
    ),
  );
}
```
Con:
```dart
// DOPO
void _navigateToConfirmation() {
  if (_selectedTimeSlot == null) {
    _showErrorMessage('Seleziona un orario per continuare');
    return;
  }

  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (context) => BookingConfirmationPage(
        section: widget.section,
        selectedServices: widget.selectedServices,
        totalDuration: widget.totalDuration,
        totalPrice: widget.totalPrice,
        selectedDate: _selectedDate,
        selectedTimeSlot: _selectedTimeSlot!,
        selectedStylist: widget.selectedStylist,
      ),
    ),
  );
}
```

- [ ] **Step 6: Aggiorna riferimenti a _navigateToStylistSelection nel build**

Nel `bottomNavigationBar` (circa riga 634), cambiare:
```dart
onPressed: _navigateToStylistSelection,
```
Con:
```dart
onPressed: _navigateToConfirmation,
```

E aggiornare il testo del pulsante (circa riga 646):
```dart
// PRIMA
'Scegli Stylist - ${_formatDate(_selectedDate)} alle $_selectedTimeSlot',
```
Con:
```dart
// DOPO
'Conferma con ${widget.selectedStylist['descrizione']} - $_selectedTimeSlot',
```

- [ ] **Step 7: Aggiorna AppBar per mostrare il nome dello stylist**

Nel `build`, nell'AppBar, sostituire il title:
```dart
// PRIMA
title: const Text(
  'Seleziona Data e Ora',
  style: TextStyle(
    color: Colors.white,
    fontSize: 18,
    fontWeight: FontWeight.bold,
  ),
),
```
Con:
```dart
// DOPO
title: Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    const Text(
      'Seleziona Data e Ora',
      style: TextStyle(
        color: Colors.white,
        fontSize: 18,
        fontWeight: FontWeight.bold,
      ),
    ),
    Text(
      widget.selectedStylist['descrizione'] ?? '',
      style: const TextStyle(
        color: Colors.white70,
        fontSize: 12,
      ),
    ),
  ],
),
```

- [ ] **Step 8: Commit**
```bash
git add lib/datetime_selection_page.dart
git commit -m "feat: filtra slot disponibili per stylist scelto, naviga a conferma"
```

---

## Task 4: Build e push

- [ ] **Step 1: Verifica compilazione**
```bash
flutter analyze
```
Expected: no errors.

- [ ] **Step 2: Build AAB Android**
```bash
flutter build appbundle --release
```

- [ ] **Step 3: Push a git**
```bash
git push origin master
```
