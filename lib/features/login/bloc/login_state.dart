part of 'login_bloc.dart';

enum LoginStatus { initial, submitting, success, failure }

class LoginState extends Equatable {
  LoginState({
    CountryCode? country,
    this.mobile = '',
    this.status = LoginStatus.initial,
    this.error,
    this.showValidation = false,
  }) : country = country ?? CountryCode.india;

  final CountryCode country;

  /// National number, digits only.
  final String mobile;
  final LoginStatus status;

  /// API failure message.
  final String? error;

  /// Show the validation message even before the number is complete
  /// (set when Continue is attempted with an invalid number).
  final bool showValidation;

  bool get isValid => country.isValid(mobile);

  /// Number sent to the API, e.g. "+919876543210".
  String get phone => country.toE164(mobile);

  /// Message under the field, or null when there is nothing to say.
  String? get validationMessage {
    if (isValid) return null;
    if (mobile.isEmpty) {
      return showValidation ? AppStrings.mobileRequired : null;
    }
    if (mobile.length < country.length) {
      return showValidation ? AppStrings.mobileIncomplete : null;
    }
    return AppStrings.invalidMobileFor(country.name);
  }

  LoginState copyWith({
    CountryCode? country,
    String? mobile,
    LoginStatus? status,
    String? error,
    bool? showValidation,
  }) => LoginState(
    country: country ?? this.country,
    mobile: mobile ?? this.mobile,
    status: status ?? this.status,
    error: error,
    showValidation: showValidation ?? this.showValidation,
  );

  @override
  List<Object?> get props => [country, mobile, status, error, showValidation];
}
