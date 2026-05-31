String formatMoney(int amount, String symbol) {
  // Add thousands separators if necessary, e.g. 1,000,000
  final formatter = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
  String formattedAmount = amount.toString().replaceAllMapped(formatter, (Match m) => '${m[1]},');
  
  // E.g., if symbol is $, put it before. If it's a coin like 🪙, maybe after? Let's default to before
  return '$symbol$formattedAmount';
}
