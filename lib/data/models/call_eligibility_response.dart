/// `POST /api/calls/check-eligibility` response: whether the user has
/// enough diamonds (or an active first-call free trial) for a call with
/// the given partner.
class CallEligibilityResponse {
  const CallEligibilityResponse({
    required this.hasEnoughDiamonds,
    this.freeCallAvailable = false,
    this.freeCallSeconds = 0,
  });

  factory CallEligibilityResponse.fromJson(Map<String, dynamic> json) {
    final value = json['hasEnoughDiamonds'] ?? json['eligible'];
    final rawSeconds = json['freeCallSeconds'];
    final parsedSeconds = rawSeconds is num
        ? rawSeconds.toInt()
        : (int.tryParse('$rawSeconds') ?? 0);
    final freeAvailable =
        json['freeCallAvailable'] == true || parsedSeconds > 0;
    return CallEligibilityResponse(
      hasEnoughDiamonds: value == true,
      freeCallAvailable: freeAvailable,
      freeCallSeconds: parsedSeconds > 0
          ? parsedSeconds
          : (freeAvailable ? 30 : 0),
    );
  }

  final bool hasEnoughDiamonds;
  final bool freeCallAvailable;
  final int freeCallSeconds;

  Map<String, dynamic> toJson() => {
    'hasEnoughDiamonds': hasEnoughDiamonds,
    'freeCallAvailable': freeCallAvailable,
    'freeCallSeconds': freeCallSeconds,
  };
}
