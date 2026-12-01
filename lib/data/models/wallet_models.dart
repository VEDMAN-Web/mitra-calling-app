import 'package:equatable/equatable.dart';

import '../../core/utils/json_parsing.dart';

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
      amountPaise: isDebit && amount > 0 ? -amount : amount,
      label:
          Json.string(
            Json.pick(json, const ['description', 'note', 'reason', 'label']),
          ) ??
          _humanize(type),
      createdAt: Json.date(json['createdAt']),
    );
  }

  static String _humanize(String type) {
    if (type.isEmpty) return 'Transaction';
    final words = type.replaceAll(RegExp('[_-]'), ' ');
    return words[0].toUpperCase() + words.substring(1);
  }

  final String id;

  /// Positive for money in, negative for money out.
  final int amountPaise;
  final String label;
  final DateTime? createdAt;

  bool get isCredit => amountPaise >= 0;

  @override
  List<Object?> get props => [id, amountPaise, label, createdAt];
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
    this.upiId,
    this.accountHolder,
    this.accountNumber,
    this.ifsc,
    this.pan,
    this.status = 'pending',
    this.rejectionReason,
  });

  factory PayoutAccount.fromJson(Map<String, dynamic> json) => PayoutAccount(
    method: PayoutMethod.fromApi(json['method']),
    upiId: Json.string(json['upiId']),
    accountHolder: Json.string(json['accountHolder']),
    accountNumber: Json.string(
      Json.pick(json, const [
        'accountNumberMasked',
        'accountNumber',
        'maskedAccountNumber',
      ]),
    ),
    ifsc: Json.string(json['ifsc']),
    pan: Json.string(Json.pick(json, const ['panMasked', 'pan'])),
    status: Json.string(json['status']) ?? 'pending',
    rejectionReason: Json.string(
      Json.pick(json, const ['rejectionReason', 'reason']),
    ),
  );

  final PayoutMethod method;
  final String? upiId;
  final String? accountHolder;
  final String? accountNumber;
  final String? ifsc;
  final String? pan;

  /// pending, approved or rejected.
  final String status;
  final String? rejectionReason;

  String get summary => method == PayoutMethod.upi
      ? (upiId ?? '')
      : [
          accountHolder,
          accountNumber,
          ifsc,
        ].whereType<String>().where((s) => s.isNotEmpty).join(' • ');

  @override
  List<Object?> get props => [
    method,
    upiId,
    accountHolder,
    accountNumber,
    ifsc,
    pan,
    status,
    rejectionReason,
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

  final PayoutMethod method;
  final String upiId;
  final String accountHolder;
  final String accountNumber;
  final String ifsc;
  final String pan;

  bool get isValid => method == PayoutMethod.upi
      ? upiId.trim().contains('@')
      : accountHolder.trim().isNotEmpty &&
            accountNumber.trim().length >= 6 &&
            ifsc.trim().length == 11;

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
    this.createdAt,
    this.note,
  });

  factory WithdrawalRequest.fromJson(Map<String, dynamic> json) =>
      WithdrawalRequest(
        id: Json.id(json['_id'] ?? json['id']),
        amountPaise: Json.integer(json['amountPaise']) ?? 0,
        status: Json.string(json['status']) ?? 'pending',
        createdAt: Json.date(json['createdAt']),
        note: Json.string(
          Json.pick(json, const ['rejectionReason', 'reason', 'utr']),
        ),
      );

  final String id;
  final int amountPaise;

  /// pending, paid or rejected.
  final String status;
  final DateTime? createdAt;
  final String? note;

  @override
  List<Object?> get props => [id, amountPaise, status, createdAt, note];
}
