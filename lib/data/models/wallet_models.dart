import 'package:equatable/equatable.dart';

import '../../core/utils/json_parsing.dart';

/// Minimum withdrawal amount in paise (`₹500`).
const int kMinWithdrawalPaise = 50000;

/// `GET /partners/wallet`. All amounts are in paise.
class WalletSummary extends Equatable {
  const WalletSummary({
    this.availablePaise = 0,
    this.pendingPaise = 0,
    this.earnedTodayPaise = 0,
    this.canWithdraw = false,
    this.whyNot,
  });

  factory WalletSummary.fromJson(Map<String, dynamic> json) => WalletSummary(
    availablePaise: Json.integer(json['availablePaise']) ?? 0,
    pendingPaise: Json.integer(json['pendingPaise']) ?? 0,
    earnedTodayPaise: Json.integer(json['earnedTodayPaise']) ?? 0,
    canWithdraw: Json.boolean(json['canWithdraw']),
    whyNot: Json.string(json['whyNot']),
  );

  final int availablePaise;
  final int pendingPaise;
  final int earnedTodayPaise;
  final bool canWithdraw;

  /// Why withdrawing is blocked, when [canWithdraw] is false.
  final String? whyNot;

  @override
  List<Object?> get props => [
    availablePaise,
    pendingPaise,
    earnedTodayPaise,
    canWithdraw,
    whyNot,
  ];
}

/// One ledger line from `GET /partners/wallet/transactions`.
class WalletTransaction extends Equatable {
  const WalletTransaction({
    required this.id,
    required this.amountPaise,
    required this.label,
    this.type = '',
    this.createdAt,
  });

  factory WalletTransaction.fromJson(Map<String, dynamic> json) {
    final amount =
        Json.integer(Json.pick(json, const ['amountPaise', 'amount'])) ?? 0;
    final direction = Json.string(json['direction']);
    final isDebit = direction == 'debit' || direction == 'out';
    final type = Json.string(json['type']) ?? '';
    return WalletTransaction(
      id: Json.id(json['_id'] ?? json['id']),
      type: type,
      amountPaise: isDebit && amount > 0 ? -amount : amount,
      label:
          Json.string(
            Json.pick(json, const ['label', 'description', 'note', 'reason']),
          ) ??
          _humanize(type),
      createdAt: Json.date(json['createdAt']),
    );
  }

  static String _humanize(String type) {
    switch (type) {
      case 'call_pay':
        return 'Call pay';
      case 'gift_bonus':
        return 'Gift bonus';
      case 'fixed_pay':
        return 'Fixed pay';
      case 'withdrawal':
        return 'Withdrawal';
      case 'withdrawal_reversal':
        return 'Withdrawal reversal';
      case 'adjustment':
        return 'Adjustment';
    }
    if (type.isEmpty) return 'Transaction';
    final words = type.replaceAll(RegExp('[_-]'), ' ');
    return words[0].toUpperCase() + words.substring(1);
  }

  final String id;
  final String type;

  /// Positive for money in, negative for money out.
  final int amountPaise;
  final String label;
  final DateTime? createdAt;

  bool get isCredit => amountPaise >= 0;

  @override
  List<Object?> get props => [id, type, amountPaise, label, createdAt];
}

enum PayoutMethod {
  upi('upi', 'UPI'),
  bank('bank', 'Bank account');

  const PayoutMethod(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PayoutMethod fromApi(Object? v) =>
      v == bank.apiValue ? PayoutMethod.bank : PayoutMethod.upi;
}

/// Saved payout details (masked) from `GET/PUT /partners/payout-account`.
class PayoutAccount extends Equatable {
  const PayoutAccount({
    required this.method,
    this.maskedTo,
    this.upiId,
    this.accountHolder,
    this.accountNumber,
    this.ifsc,
    this.pan,
    this.hasPan = false,
    this.status = 'approved',
    this.rejectReason,
  });

  factory PayoutAccount.fromJson(Map<String, dynamic> json) {
    final pan = Json.string(Json.pick(json, const ['panMasked', 'pan']));
    final upiId = Json.string(json['upiId']);
    final accountNumber = Json.string(
      Json.pick(json, const [
        'accountNumberMasked',
        'accountNumber',
        'maskedAccountNumber',
      ]),
    );
    final maskedTo = Json.string(json['maskedTo']);
    return PayoutAccount(
      method: PayoutMethod.fromApi(json['method']),
      maskedTo: maskedTo,
      upiId: upiId,
      accountHolder: Json.string(json['accountHolder']),
      accountNumber: accountNumber,
      ifsc: Json.string(json['ifsc']),
      pan: pan,
      hasPan: Json.boolean(
        json['hasPan'],
        fallback: pan != null && pan.trim().isNotEmpty,
      ),
      status: Json.string(json['status']) ?? 'approved',
      rejectReason: Json.string(
        Json.pick(json, const ['rejectReason', 'rejectionReason', 'reason']),
      ),
    );
  }

  final PayoutMethod method;
  final String? maskedTo;
  final String? upiId;
  final String? accountHolder;
  final String? accountNumber;
  final String? ifsc;
  final String? pan;
  final bool hasPan;

  /// `approved` or `rejected`.
  final String status;
  final String? rejectReason;

  /// Backwards-compatible alias.
  String? get rejectionReason => rejectReason;

  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';

  String get displayTo {
    if (maskedTo != null && maskedTo!.isNotEmpty) return maskedTo!;
    if (method == PayoutMethod.upi) return upiId ?? '';
    return accountNumber ?? '';
  }

  String get summary {
    if (maskedTo != null && maskedTo!.isNotEmpty) {
      if (method == PayoutMethod.upi) return maskedTo!;
      return [
        if (accountHolder != null && accountHolder!.isNotEmpty) accountHolder!,
        maskedTo!,
        if (ifsc != null && ifsc!.isNotEmpty) ifsc!,
      ].join(' • ');
    }
    return method == PayoutMethod.upi
        ? (upiId ?? '')
        : [
            accountHolder,
            accountNumber,
            ifsc,
          ].whereType<String>().where((s) => s.isNotEmpty).join(' • ');
  }

  @override
  List<Object?> get props => [
    method,
    maskedTo,
    upiId,
    accountHolder,
    accountNumber,
    ifsc,
    pan,
    hasPan,
    status,
    rejectReason,
  ];
}

/// Body for `PUT /partners/payout-account`.
class PayoutAccountInput extends Equatable {
  const PayoutAccountInput({
    required this.method,
    this.upiId = '',
    this.accountHolder = '',
    this.accountNumber = '',
    this.ifsc = '',
    this.pan = '',
  });

  static final RegExp upiPattern = RegExp(r'^[a-zA-Z0-9.\-_]+@[a-zA-Z0-9.\-_]+$');
  static final RegExp panPattern = RegExp(r'^[A-Z]{5}[0-9]{4}[A-Z]$');

  final PayoutMethod method;
  final String upiId;
  final String accountHolder;
  final String accountNumber;
  final String ifsc;
  final String pan;

  bool get isUpiValid => upiPattern.hasMatch(upiId.trim());

  bool get isBankValid =>
      accountHolder.trim().isNotEmpty &&
      accountNumber.trim().length >= 6 &&
      ifsc.trim().length == 11;

  bool get isPanValid {
    final trimmed = pan.trim().toUpperCase();
    return trimmed.isEmpty || trimmed.length == 10;
  }

  bool get isValid =>
      (method == PayoutMethod.upi ? isUpiValid : isBankValid) && isPanValid;

  Map<String, dynamic> toJson() => {
    'method': method.apiValue,
    if (method == PayoutMethod.upi) 'upiId': upiId.trim(),
    if (method == PayoutMethod.bank) ...{
      'accountHolder': accountHolder.trim(),
      'accountNumber': accountNumber.trim(),
      'ifsc': ifsc.trim().toUpperCase(),
    },
    if (pan.trim().isNotEmpty) 'pan': pan.trim().toUpperCase(),
  };

  PayoutAccountInput copyWith({
    PayoutMethod? method,
    String? upiId,
    String? accountHolder,
    String? accountNumber,
    String? ifsc,
    String? pan,
  }) => PayoutAccountInput(
    method: method ?? this.method,
    upiId: upiId ?? this.upiId,
    accountHolder: accountHolder ?? this.accountHolder,
    accountNumber: accountNumber ?? this.accountNumber,
    ifsc: ifsc ?? this.ifsc,
    pan: pan ?? this.pan,
  );

  @override
  List<Object?> get props => [
    method,
    upiId,
    accountHolder,
    accountNumber,
    ifsc,
    pan,
  ];
}

/// One request from `GET/POST /partners/withdrawals`.
class WithdrawalRequest extends Equatable {
  const WithdrawalRequest({
    required this.id,
    required this.amountPaise,
    required this.status,
    this.payoutMode,
    this.payToMethod,
    this.payToMaskedTo,
    this.utr,
    this.rejectReason,
    this.requestedAt,
    this.processedAt,
  });

  factory WithdrawalRequest.fromJson(Map<String, dynamic> json) {
    final payTo = Json.map(json['payTo']);
    return WithdrawalRequest(
      id: Json.id(json['_id'] ?? json['id']),
      amountPaise: Json.integer(json['amountPaise']) ?? 0,
      status: Json.string(json['status']) ?? 'requested',
      payoutMode: Json.string(json['payoutMode']),
      payToMethod: Json.string(payTo['method']),
      payToMaskedTo: Json.string(payTo['maskedTo']),
      utr: Json.string(json['utr']),
      rejectReason: Json.string(
        Json.pick(json, const ['rejectReason', 'rejectionReason', 'reason']),
      ),
      requestedAt: Json.date(
        Json.pick(json, const ['requestedAt', 'createdAt']),
      ),
      processedAt: Json.date(json['processedAt']),
    );
  }

  final String id;
  final int amountPaise;

  /// `requested`, `processing`, `paid`, or `rejected` (or legacy `pending`).
  final String status;
  final String? payoutMode;
  final String? payToMethod;
  final String? payToMaskedTo;
  final String? utr;
  final String? rejectReason;
  final DateTime? requestedAt;
  final DateTime? processedAt;

  DateTime? get createdAt => requestedAt;
  String? get note => rejectReason ?? utr;

  bool get isRequested => status == 'requested' || status == 'pending';
  bool get isProcessing => status == 'processing';
  bool get isPaid => status == 'paid' || status == 'completed';
  bool get isRejected => status == 'rejected';
  bool get isActive => isRequested || isProcessing;

  @override
  List<Object?> get props => [
    id,
    amountPaise,
    status,
    payoutMode,
    payToMethod,
    payToMaskedTo,
    utr,
    rejectReason,
    requestedAt,
    processedAt,
  ];
}

/// Real-time gift received event (`gift:received`).
class GiftReceivedEvent extends Equatable {
  const GiftReceivedEvent({
    this.giftId = '',
    this.giftName = 'Gift',
    this.emoji = '🎁',
    this.from = '',
    this.valueDiamonds = 0,
    this.bonusInr = 0,
    this.callId,
    this.createdAt,
  });

  static GiftReceivedEvent? tryParse(Object? data) {
    final json = Json.map(data);
    if (json.isEmpty) return null;
    final gift = Json.map(json['gift']);
    final fromMap = Json.map(json['from']);
    final bonusPaise = Json.integer(json['bonusPaise']);
    final bonusInr =
        Json.number(json['bonusInr']) ??
        (bonusPaise != null ? bonusPaise / 100 : 0);
    return GiftReceivedEvent(
      giftId: Json.id(json['giftId'] ?? gift['id'] ?? gift['_id']),
      giftName:
          Json.string(
            Json.pick(json, const ['label', 'giftName', 'name']) ??
                Json.pick(gift, const ['label', 'name']),
          ) ??
          'Gift',
      emoji: Json.string(json['emoji'] ?? gift['emoji']) ?? '🎁',
      from:
          Json.string(
            fromMap['name'] ??
                Json.pick(json, const ['from', 'senderName', 'userName']),
          ) ??
          '',
      valueDiamonds:
          Json.integer(json['valueDiamonds'] ?? gift['valueDiamonds']) ?? 0,
      bonusInr: bonusInr,
      callId: Json.string(json['callId']),
      createdAt: Json.date(json['createdAt']),
    );
  }

  final String giftId;
  final String giftName;
  final String emoji;
  final String from;
  final int valueDiamonds;
  final num bonusInr;
  final String? callId;
  final DateTime? createdAt;

  int get bonusPaise => (bonusInr * 100).round();

  @override
  List<Object?> get props => [
    giftId,
    giftName,
    emoji,
    from,
    valueDiamonds,
    bonusInr,
    callId,
    createdAt,
  ];
}

/// Real-time notification (`notification:new` or OneSignal push payload).
class PartnerNotificationEvent extends Equatable {
  const PartnerNotificationEvent({
    required this.type,
    this.title,
    this.message,
    this.reason,
  });

  static const String giftReceived = 'gift_received';
  static const String payoutAccountRejected = 'payout_account_rejected';
  static const String withdrawalPaid = 'withdrawal_paid';
  static const String withdrawalRejected = 'withdrawal_rejected';

  static PartnerNotificationEvent? tryParse(Object? raw) {
    final json = Json.map(raw);
    if (json.isEmpty) return null;
    final data = Json.map(json['data']);
    final type = Json.string(json['type'] ?? data['type']) ?? '';
    if (type.isEmpty) return null;
    return PartnerNotificationEvent(
      type: type,
      title: Json.string(json['title']),
      message: Json.string(json['message'] ?? json['body']),
      reason: Json.string(
        Json.pick(data, const ['reason', 'rejectReason']) ??
            Json.pick(json, const ['reason', 'rejectReason']),
      ),
    );
  }

  final String type;
  final String? title;
  final String? message;
  final String? reason;

  bool get isPayoutAccountEvent => type == payoutAccountRejected;

  bool get isWithdrawalEvent =>
      type == withdrawalPaid || type == withdrawalRejected;

  @override
  List<Object?> get props => [type, title, message, reason];
}
