import 'package:intl/intl.dart';

/// Shared display formatters for Orderyar mobile UI.
class AppFormatters {
  const AppFormatters._();

  static final NumberFormat _pkrWhole = NumberFormat('#,##0', 'en_PK');
  static final NumberFormat _pkrDecimal = NumberFormat('#,##0.00', 'en_PK');

  static String formatPkr(num amount) {
    final value = amount.toDouble();
    final isWhole = value == value.roundToDouble();
    return 'Rs. ${isWhole ? _pkrWhole.format(value) : _pkrDecimal.format(value)}';
  }

  static final DateFormat _dateTime = DateFormat('d MMM, h:mm a');

  static String formatDateTime(DateTime dt) => _dateTime.format(dt.toLocal());
}
