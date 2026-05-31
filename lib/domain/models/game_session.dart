class GameSession {
  final String roomId;
  final String currency;
  final int passGoAmount;
  final String mode; // "QR" or "CARD"
  final String status; // "WAITING", "IN_PROGRESS", "END"
  final int startingAmount;
  final String? boardThemeId;

  GameSession({
    required this.roomId,
    required this.currency,
    required this.passGoAmount,
    required this.mode,
    required this.status,
    required this.startingAmount,
    this.boardThemeId,
  });

  factory GameSession.fromMap(Map<String, dynamic> data) {
    return GameSession(
      roomId: data['roomId'] ?? '',
      currency: data['currency'] ?? '\$',
      passGoAmount: data['passGoAmount'] ?? 200,
      mode: data['mode'] ?? 'QR',
      status: data['status'] ?? 'WAITING',
      startingAmount: data['startingAmount'] ?? 1500,
      boardThemeId: data['boardThemeId'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'roomId': roomId,
      'currency': currency,
      'passGoAmount': passGoAmount,
      'mode': mode,
      'status': status,
      'startingAmount': startingAmount,
      'boardThemeId': boardThemeId,
    };
  }
}
