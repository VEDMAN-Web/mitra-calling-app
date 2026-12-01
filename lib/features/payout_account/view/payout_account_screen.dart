import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/labeled_text_field.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/tip_card.dart';
import '../../../data/models/wallet_models.dart';
import '../../../data/repositories/wallet_repository.dart';
import '../bloc/payout_account_bloc.dart';

/// Add or change UPI / bank payout details. Pops `true` once saved.
class PayoutAccountScreen extends StatelessWidget {
  const PayoutAccountScreen({super.key, this.current});

  final PayoutAccount? current;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => PayoutAccountBloc(
        repository: ctx.read<WalletRepository>(),
        current: current,
      ),
      child: BlocListener<PayoutAccountBloc, PayoutAccountState>(
        listenWhen: (p, c) => p.status != c.status,
        listener: (context, state) {
          if (state.status == PayoutAccountStatus.saved) {
            AppSnackbar.show(context, AppStrings.payoutSaved);
            Navigator.of(context).pop(true);
          } else if (state.status == PayoutAccountStatus.failure &&
              state.error != null) {
            AppSnackbar.error(context, state.error!);
          }
        },
        child: Scaffold(
          body: LightBackground(
            child: SafeArea(
              child: Column(
                children: [
                  const PartnerAppBar(title: AppStrings.payoutDetails),
                  const Expanded(child: ContentWidth(child: _Form())),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Form extends StatefulWidget {
  const _Form();

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  late final PayoutAccountInput _initial = context
      .read<PayoutAccountBloc>()
      .state
      .input;
  late final _upi = TextEditingController(text: _initial.upiId);
  late final _holder = TextEditingController(text: _initial.accountHolder);
  late final _number = TextEditingController(text: _initial.accountNumber);
  late final _ifsc = TextEditingController(text: _initial.ifsc);
  late final _pan = TextEditingController(text: _initial.pan);

  @override
  void dispose() {
    for (final c in [_upi, _holder, _number, _ifsc, _pan]) {
      c.dispose();
    }
    super.dispose();
  }

  void _update(PayoutAccountInput Function(PayoutAccountInput input) change) {
    final bloc = context.read<PayoutAccountBloc>();
    bloc.add(PayoutAccountChanged(change(bloc.state.input)));
  }

  @override
  Widget build(BuildContext context) {
    final upper = [UpperCaseTextFormatter()];
    return BlocBuilder<PayoutAccountBloc, PayoutAccountState>(
      builder: (context, state) {
        final input = state.input;
        final isUpi = input.method == PayoutMethod.upi;
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.pagePadding,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 20),
              const Text(
                AppStrings.payoutMethod,
                style: AppTypography.fieldLabel,
              ),
              const SizedBox(height: AppDimensions.sm),
              Row(
                children: [
                  for (final method in PayoutMethod.values) ...[
                    Expanded(
                      child: _MethodOption(
                        method: method,
                        selected: input.method == method,
                        onTap: () => _update((i) => i.copyWith(method: method)),
                      ),
                    ),
                    if (method != PayoutMethod.values.last)
                      const SizedBox(width: 10),
                  ],
                ],
              ),
              const SizedBox(height: 22),
              if (isUpi)
                LabeledTextField(
                  label: AppStrings.upiId,
                  hint: AppStrings.upiHint,
                  controller: _upi,
                  keyboardType: TextInputType.emailAddress,
                  onChanged: (v) => _update((i) => i.copyWith(upiId: v)),
                )
              else ...[
                LabeledTextField(
                  label: AppStrings.accountHolder,
                  controller: _holder,
                  onChanged: (v) =>
                      _update((i) => i.copyWith(accountHolder: v)),
                ),
                const SizedBox(height: 18),
                LabeledTextField(
                  label: AppStrings.accountNumber,
                  controller: _number,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (v) =>
                      _update((i) => i.copyWith(accountNumber: v)),
                ),
                const SizedBox(height: 18),
                LabeledTextField(
                  label: AppStrings.ifsc,
                  controller: _ifsc,
                  inputFormatters: [
                    ...upper,
                    LengthLimitingTextInputFormatter(11),
                  ],
                  onChanged: (v) => _update((i) => i.copyWith(ifsc: v)),
                ),
              ],
              const SizedBox(height: 18),
              LabeledTextField(
                label: AppStrings.panOptional,
                controller: _pan,
                inputFormatters: [
                  ...upper,
                  LengthLimitingTextInputFormatter(10),
                ],
                onChanged: (v) => _update((i) => i.copyWith(pan: v)),
              ),
              const SizedBox(height: 18),
              const TipCard(text: AppStrings.payoutAccountNote),
              const SizedBox(height: 22),
              PrimaryButton(
                label: AppStrings.savePayoutDetails,
                isLoading: state.status == PayoutAccountStatus.saving,
                onPressed: input.isValid
                    ? () {
                        FocusScope.of(context).unfocus();
                        context.read<PayoutAccountBloc>().add(
                          const PayoutAccountSubmitted(),
                        );
                      }
                    : null,
              ),
              const SizedBox(height: AppDimensions.xxl),
            ],
          ),
        );
      },
    );
  }
}

class _MethodOption extends StatelessWidget {
  const _MethodOption({
    required this.method,
    required this.selected,
    required this.onTap,
  });

  final PayoutMethod method;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      scale: 0.98,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.requestCardBg : AppColors.surface,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          border: Border.all(
            color: selected ? AppColors.selectedBorder : AppColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Text(
          method.label,
          style: AppTypography.rowTitle.copyWith(
            fontSize: 14,
            color: selected ? AppColors.purpleDeep : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}
