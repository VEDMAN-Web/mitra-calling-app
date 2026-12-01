import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/country_code.dart';
import '../../../data/repositories/auth_repository.dart';
import '../bloc/otp_bloc.dart';

/// Enter the 6-digit code sent to the partner's mobile number.
class OtpScreen extends StatelessWidget {
  const OtpScreen({super.key, required this.phone});

  /// Full number in E.164, e.g. "+919876543210".
  final String phone;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) =>
          OtpBloc(repository: ctx.read<AuthRepository>(), phone: phone),
      child: MultiBlocListener(
        listeners: [
          BlocListener<OtpBloc, OtpState>(
            listenWhen: (p, c) =>
                p.status != c.status && c.status == OtpStatus.verified,
            listener: (context, state) =>
                Navigator.of(context)
                    .pushNamedAndRemoveUntil(state.nextRoute!, (_) => false),
          ),
          BlocListener<OtpBloc, OtpState>(
            listenWhen: (p, c) => p.noticeId != c.noticeId,
            listener: (context, state) =>
                AppSnackbar.show(context, state.notice!),
          ),
        ],
        child: Scaffold(
          body: LightBackground(
            child: SafeArea(
              child: Column(
                children: [
                  const PartnerAppBar(title: AppStrings.verifyOtp),
                  Expanded(
                    child: ContentWidth(
                      child: FillScrollView(child: _OtpForm(phone: phone)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OtpForm extends StatelessWidget {
  const _OtpForm({required this.phone});

  final String phone;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<OtpBloc>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 36),
        Center(
          child: Container(
            width: 96,
            height: 96,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFF8D9F8), Color(0xFFEACDF5)],
              ),
            ),
            child: const Icon(
              Icons.sms_outlined,
              size: 40,
              color: AppColors.purpleBright,
            ),
          ),
        ),
        const SizedBox(height: 26),
        const Text(
          AppStrings.enterOtp,
          textAlign: TextAlign.center,
          style: AppTypography.headline,
        ),
        const SizedBox(height: 8),
        // "We sent it to +91 98765 43210  ✎ Edit"
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${AppStrings.otpSentTo}${CountryCode.formatE164(phone)}',
              textAlign: TextAlign.center,
              style: AppTypography.subtitle,
            ),
            const SizedBox(width: 6),
            PressableScale(
              key: const Key('edit-number'),
              onTap: () => Navigator.of(context).maybePop(),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.edit_rounded,
                      size: 14,
                      color: AppColors.purpleBright,
                    ),
                    SizedBox(width: 3),
                    Text(
                      AppStrings.editNumber,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.purpleBright,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 30),
        BlocBuilder<OtpBloc, OtpState>(
          buildWhen: (p, c) => p.status != c.status || p.error != c.error,
          builder: (context, state) {
            final hasError =
                state.status == OtpStatus.failure && state.error != null;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OtpCodeInput(
                  length: OtpBloc.length,
                  hasError: hasError,
                  enabled: state.status != OtpStatus.verifying,
                  onChanged: (v) => bloc.add(OtpChanged(v)),
                  // Verify as soon as the last digit is in.
                  onCompleted: (_) => bloc.add(const OtpSubmitted()),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  child: hasError
                      ? Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            state.error!,
                            key: const Key('otp-error'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.decline,
                            ),
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 22),
        BlocBuilder<OtpBloc, OtpState>(
          buildWhen: (p, c) =>
              p.secondsLeft != c.secondsLeft || p.isResending != c.isResending,
          builder: (context, state) => _ResendRow(
            secondsLeft: state.secondsLeft,
            isResending: state.isResending,
            onResend: () => bloc.add(const OtpResendRequested()),
          ),
        ),
        const SizedBox(height: 28),
        const Spacer(),
        BlocBuilder<OtpBloc, OtpState>(
          buildWhen: (p, c) =>
              p.status != c.status ||
              (p.otp.length == OtpBloc.length) !=
                  (c.otp.length == OtpBloc.length),
          builder: (context, state) => PrimaryButton(
            label: AppStrings.verify,
            showArrow: true,
            isLoading: state.status == OtpStatus.verifying,
            onPressed: state.otp.length == OtpBloc.length
                ? () {
                    FocusScope.of(context).unfocus();
                    bloc.add(const OtpSubmitted());
                  }
                : null,
          ),
        ),
        const SizedBox(height: AppDimensions.xxl),
      ],
    );
  }
}

class _ResendRow extends StatelessWidget {
  const _ResendRow({
    required this.secondsLeft,
    required this.isResending,
    required this.onResend,
  });

  final int secondsLeft;
  final bool isResending;
  final VoidCallback onResend;

  @override
  Widget build(BuildContext context) {
    final waiting = secondsLeft > 0;
    final mm = (secondsLeft ~/ 60).toString().padLeft(2, '0');
    final ss = (secondsLeft % 60).toString().padLeft(2, '0');
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 4,
      children: [
        const Text(
          AppStrings.didntGetCode,
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
        if (isResending)
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else
          PressableScale(
            onTap: waiting ? null : onResend,
            child: Text(
              waiting ? '${AppStrings.resendIn}$mm:$ss' : AppStrings.resendOtp,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: waiting
                    ? AppColors.textSecondary
                    : AppColors.purpleBright,
              ),
            ),
          ),
      ],
    );
  }
}

/// One box per digit: typing moves forward, backspace on an empty box moves
/// back, and pasting (or SMS autofill) spreads the code across the boxes.
class OtpCodeInput extends StatefulWidget {
  const OtpCodeInput({
    super.key,
    required this.length,
    required this.onChanged,
    required this.onCompleted,
    this.hasError = false,
    this.enabled = true,
  });

  final int length;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onCompleted;
  final bool hasError;
  final bool enabled;

  @override
  State<OtpCodeInput> createState() => _OtpCodeInputState();
}

class _OtpCodeInputState extends State<OtpCodeInput> {
  late final List<TextEditingController> _controllers = List.generate(
    widget.length,
    (_) => TextEditingController(),
  );
  late final List<FocusNode> _nodes = List.generate(
    widget.length,
    (i) => FocusNode(onKeyEvent: (node, event) => _onKey(i, event)),
  );

  String get _code => _controllers.map((c) => c.text).join();

  @override
  void initState() {
    super.initState();
    for (final node in _nodes) {
      node.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  /// Backspace on an empty box clears the previous one and moves there.
  KeyEventResult _onKey(int index, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.backspace ||
        _controllers[index].text.isNotEmpty ||
        index == 0) {
      return KeyEventResult.ignored;
    }
    _controllers[index - 1].clear();
    _nodes[index - 1].requestFocus();
    _notify();
    return KeyEventResult.handled;
  }

  void _onBoxChanged(int index, String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 1) {
      // Paste or autofill: fill from this box onwards.
      _fillFrom(digits.length >= widget.length ? 0 : index, digits);
      return;
    }
    _controllers[index].text = digits;
    if (digits.isNotEmpty && index < widget.length - 1) {
      _nodes[index + 1].requestFocus();
    }
    _notify();
  }

  void _fillFrom(int start, String digits) {
    var i = start;
    for (final d in digits.split('')) {
      if (i >= widget.length) break;
      _controllers[i].text = d;
      i++;
    }
    _nodes[(i).clamp(0, widget.length - 1)].requestFocus();
    _notify();
  }

  void _notify() {
    final code = _code;
    widget.onChanged(code);
    if (code.length == widget.length) {
      FocusScope.of(context).unfocus();
      widget.onCompleted(code);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = 10.0;
    const maxBox = 54.0;
    // Boxes share the width (so small phones fit) but never exceed maxBox.
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxBox * widget.length + gap * (widget.length - 1),
        ),
        child: Row(
          children: [
            for (var i = 0; i < widget.length; i++) ...[
              if (i > 0) const SizedBox(width: gap),
              Expanded(child: SizedBox(height: 58, child: _box(i))),
            ],
          ],
        ),
      ),
    );
  }

  Widget _box(int i) {
    final focused = _nodes[i].hasFocus;
    final filled = _controllers[i].text.isNotEmpty;
    final borderColor = widget.hasError
        ? AppColors.decline
        : focused
        ? AppColors.purpleBright
        : filled
        ? AppColors.selectedBorder.withValues(alpha: 0.5)
        : AppColors.fieldBorder;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
      borderSide: BorderSide(color: borderColor, width: focused ? 1.8 : 1.2),
    );
    return TextField(
      key: Key('otp-box-$i'),
      controller: _controllers[i],
      focusNode: _nodes[i],
      enabled: widget.enabled,
      autofocus: i == 0,
      onChanged: (v) => _onBoxChanged(i, v),
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      textInputAction: i == widget.length - 1
          ? TextInputAction.done
          : TextInputAction.next,
      autofillHints: i == 0 ? const [AutofillHints.oneTimeCode] : null,
      // No per-box length cap, so a pasted code arrives whole.
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      showCursor: false,
      style: const TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        color: AppColors.heading,
      ),
      decoration: InputDecoration(
        filled: true,
        fillColor: filled ? AppColors.requestCardBg : AppColors.surface,
        counterText: '',
        contentPadding: EdgeInsets.zero,
        border: border,
        enabledBorder: border,
        focusedBorder: border,
        disabledBorder: border,
      ),
    );
  }
}
