/// `POST /api/calls/check-eligibility` response: whether the user has
/// enough diamonds for a call with the given partner.
class CallEligibilityResponse {
  const CallEligibilityResponse({required this.hasEnoughDiamonds});

  factory CallEligibilityResponse.fromJson(Map<String, dynamic> json) {
    final value = json['hasEnoughDiamonds'] ?? json['eligible'];
    return CallEligibilityResponse(hasEnoughDiamonds: value == true);
  }

  final bool hasEnoughDiamonds;

  Map<String, dynamic> toJson() => {'hasEnoughDiamonds': hasEnoughDiamonds};
}
