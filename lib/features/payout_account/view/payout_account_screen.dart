import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/labeled_text_field.dart';
import '../../../core/widgets/outline_pill_button.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/tip_card.dart';
import '../../../data/models/wallet_models.dart';
import '../../../data/repositories/wallet_repository.dart';
import '../../wallet/view/wallet_screen.dart';
import '../bloc/payout_account_bloc.dart';

/// Add, view, or update UPI / bank payout details. Pops `true` if saved.
class PayoutAccountScreen extends StatelessWidget {
  const PayoutAccountScreen({super.key, this.current});

  final PayoutAccount? current;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => PayoutAccountBloc(
        repository: ctx.read<WalletRepository>(),
        current: current,
      )..add(const PayoutAccountStarted()),
      child: BlocListener<PayoutAccountBloc, PayoutAccountState>(
        listenWhen: (p, c) => p.noticeId != c.noticeId && c.notice != null,
        listener: (context, state) => AppSnackbar.show(
          context,
          state.notice!,
          isError: state.noticeIsError,
        ),
        child: BlocBuilder<PayoutAccountBloc, PayoutAccountState>(
          builder: (context, state) {
            return PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) Navigator.of(context).pop(state.didSave);
              },
              child: Scaffold(
                body: LightBackground(
                  child: SafeArea(
                    child: Column(
                      children: [
                        PartnerAppBar(
                          title: AppStrings.payoutDetails,
                          onBack: () =>
                              Navigator.of(context).pop(state.didSave),
                        ),
                        const Expanded(child: ContentWidth(child: _Body())),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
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

  void _syncControllers(PayoutAccountInput input) {
    _upi.text = input.upiId;
    _holder.text = input.accountHolder;
    _number.text = input.accountNumber;
    _ifsc.text = input.ifsc;
    _pan.text = input.pan;
  }

  void _update(PayoutAccountInput Function(PayoutAccountInput input) change) {
    final bloc = context.read<PayoutAccountBloc>();
    bloc.add(PayoutAccountChanged(change(bloc.state.input)));
  }

  void _submit(BuildContext context) {
    FocusScope.of(context).unfocus();
    context.read<PayoutAccountBloc>().add(const PayoutAccountSubmitted());
  }

  @override
  Widget build(BuildContext context) {
    final upper = [UpperCaseTextFormatter()];
    return BlocConsumer<PayoutAccountBloc, PayoutAccountState>(
      listenWhen: (p, c) =>
          (!p.isEditingForm && c.isEditingForm) ||
          (p.account != c.account && c.isEditingForm),
      listener: (_, state) => _syncControllers(state.input),
      builder: (context, state) {
        final bloc = context.read<PayoutAccountBloc>();
        if (state.loadError != null && state.account == null && !state.isLoading) {
          return ErrorRetryView(
            message: state.loadError!,
            onRetry: () => bloc.add(const PayoutAccountStarted()),
          );
        }
        final account = state.account;
        final input = state.input;
        final isUpi = input.method == PayoutMethod.upi;
        final isRejected = account?.isRejected == true;

        return RefreshIndicator(
          onRefresh: () async {
            bloc.add(const PayoutAccountStarted());
            await bloc.stream.firstWhere((s) => !s.isLoading);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.pagePadding,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.isLoading)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                const SizedBox(height: 18),
                if (account == null)
                  const TipCard(
                    text: AppStrings.addPayoutDetailsPrompt,
                  )
                else
                  _AccountStatusCard(
                    account: account,
                    isEditingForm: state.isEditingForm,
                    onEdit: () => bloc.add(const PayoutAccountEditToggled(true)),
                  ),
                if (state.isEditingForm) ...[
                  const SizedBox(height: 20),
                  if (isRejected)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusMd,
                        ),
                        border: Border.all(
                          color: AppColors.decline.withValues(alpha: 0.45),
                          width: 1.5,
                        ),
                      ),
                      child: _buildForm(
                        context,
                        state,
                        input,
                        isUpi,
                        upper,
                        buttonLabel: AppStrings.updateAndResubmit,
                      ),
                    )
                  else
                    _buildForm(
                      context,
                      state,
                      input,
                      isUpi,
                      upper,
                      buttonLabel: AppStrings.savePayoutDetails,
                    ),
                ],
                const SizedBox(height: AppDimensions.xxl),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildForm(
    BuildContext context,
    PayoutAccountState state,
    PayoutAccountInput input,
    bool isUpi,
    List<TextInputFormatter> upper, {
    required String buttonLabel,
  }) {
    final upiHelper = input.upiId.trim().isNotEmpty && !input.isUpiValid
        ? AppStrings.invalidUpiError
        : null;
    final ifscHelper = input.ifsc.trim().isNotEmpty && input.ifsc.trim().length != 11
        ? AppStrings.invalidIfscError
        : null;
    final panHelper = input.pan.trim().isNotEmpty && !input.isPanValid
        ? AppStrings.invalidPanError
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
              if (method != PayoutMethod.values.last) const SizedBox(width: 10),
            ],
          ],
        ),
        const SizedBox(height: 20),
        if (isUpi)
          LabeledTextField(
            label: AppStrings.upiId,
            hint: AppStrings.upiHint,
            controller: _upi,
            helper: upiHelper,
            keyboardType: TextInputType.emailAddress,
            onChanged: (v) => _update((i) => i.copyWith(upiId: v)),
          )
        else ...[
          LabeledTextField(
            label: AppStrings.accountHolder,
            controller: _holder,
            onChanged: (v) => _update((i) => i.copyWith(accountHolder: v)),
          ),
          const SizedBox(height: 18),
          LabeledTextField(
            label: AppStrings.accountNumber,
            controller: _number,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (v) => _update((i) => i.copyWith(accountNumber: v)),
          ),
          const SizedBox(height: 18),
          LabeledTextField(
            label: AppStrings.ifsc,
            controller: _ifsc,
            helper: ifscHelper,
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
          helper: panHelper,
          inputFormatters: [
            ...upper,
            LengthLimitingTextInputFormatter(10),
          ],
          onChanged: (v) => _update((i) => i.copyWith(pan: v)),
        ),
        if (state.error != null &&
            state.status == PayoutAccountStatus.failure) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.giftTint,
              borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
            ),
            child: Text(
              state.error!,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.decline,
              ),
            ),
          ),
        ],
        const SizedBox(height: 22),
        PrimaryButton(
          label: buttonLabel,
          isLoading: state.status == PayoutAccountStatus.saving,
          onPressed: input.isValid ? () => _submit(context) : null,
        ),
      ],
    );
  }
}

class _AccountStatusCard extends StatelessWidget {
  const _AccountStatusCard({
    required this.account,
    required this.isEditingForm,
    required this.onEdit,
  });

  final PayoutAccount account;
  final bool isEditingForm;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      (AppStrings.payoutMethod, account.method.label),
      if (account.displayTo.isNotEmpty) ('Pay to', account.displayTo),
      if (account.accountHolder != null && account.accountHolder!.isNotEmpty)
        (AppStrings.accountHolder, account.accountHolder!),
      if (account.ifsc != null && account.ifsc!.isNotEmpty)
        (AppStrings.ifsc, account.ifsc!),
      (
        'PAN',
        account.pan != null && account.pan!.isNotEmpty
            ? account.pan!
            : (account.hasPan ? 'Provided' : 'Not provided'),
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(
          color: account.isRejected
              ? AppColors.decline.withValues(alpha: 0.45)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  AppStrings.payoutDetails,
                  style: AppTypography.rowTitle,
                ),
              ),
              StatusPill(status: account.status, isPayoutAccount: true),
            ],
          ),
          const SizedBox(height: 14),
          for (final (label, value) in rows) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(label, style: AppTypography.caption),
                  ),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.heading,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (account.isRejected) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.giftTint,
                borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (account.rejectReason != null &&
                      account.rejectReason!.isNotEmpty) ...[
                    Text(
                      account.rejectReason!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.decline,
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  const Text(
                    AppStrings.payoutRejectedUpdatePrompt,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.decline,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (!isEditingForm && !account.isRejected) ...[
            const SizedBox(height: 14),
            OutlineAccentButton(
              label: AppStrings.editPayoutDetails,
              color: AppColors.purpleBright,
              onPressed: onEdit,
            ),
          ],
        ],
      ),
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
