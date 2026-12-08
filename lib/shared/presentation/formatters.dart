import 'package:intl/intl.dart';

/// Formats d'affichage en français.
abstract final class Formatters {
  static final _time = DateFormat.Hm('fr');
  static final _dayMonth = DateFormat('d MMM', 'fr');
  static final _full = DateFormat('d MMM y', 'fr');

  /// Date courte pour l'accueil : heure aujourd'hui, « Hier », sinon la date.
  static String activity(DateTime date, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    final local = date.toLocal();
    final today = DateTime(reference.year, reference.month, reference.day);
    final day = DateTime(local.year, local.month, local.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return _time.format(local);
    if (diff == 1) return 'Hier';
    if (local.year == reference.year) return _dayMonth.format(local);
    return _full.format(local);
  }

  static String time(DateTime date) => _time.format(date.toLocal());

  /// Durée au format m:ss.
  static String duration(Duration d) {
    final minutes = d.inMinutes;
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
