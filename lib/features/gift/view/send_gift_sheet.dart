import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/analytics/analytics_service.dart';
import '../../../core/call/ringtone_service.dart';
import '../../../core/facebook/facebook_events.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/coin_icon.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../data/models/diamond_package_model.dart';
import '../../../data/models/gift_model.dart';
import '../../../data/repositories/diamond_repository.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../home/home_actions.dart';
import '../../video_call/view/call_limit_dialog.dart';
import '../../wallet/bloc/diamond_bloc.dart';

T? _maybeRead<T>(BuildContext context) {
  try {
    return context.read<T>();
  } catch (_) {
    return null;
  }
}

/// Opens the 4-gift picker bottom sheet for [partnerId] on Partner Profile and
/// Chat screens (never on video call screens).
Future<void> showSendGiftSheet(
  BuildContext context, {
  required String partnerId,
  required String partnerName,
}) {
  if (partnerId.isEmpty) return Future<void>.value();
  final discoverRepo = context.read<DiscoverRepository>();
  final diamondRepo = context.read<DiamondRepository>();
  final diamondBloc = _maybeRead<DiamondBloc>(context);
  final homeActions = _maybeRead<HomeActions>(context);

  void syncBalance(int balance) {
    diamondRepo.publishBalance(balance);
    if (diamondBloc != null && !diamondBloc.isClosed) {
      diamondBloc.add(DiamondBalanceUpdated(balance));
    }
    homeActions?.updateDiamondBalance(balance);
  }

  Future<void> openRecharge() async {
    if (!context.mounted) return;
    final newBalance = await showDiamondPurchaseDialog(context);
    if (newBalance != null) {
      syncBalance(newBalance);
    } else if (diamondBloc != null && !diamondBloc.isClosed) {
      diamondBloc.add(const DiamondBalanceRequested(silent: true));
    }
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _SendGiftSheet(
      partnerId: partnerId,
      partnerName: partnerName,
      initialBalance: diamondBloc?.state.balance,
      discoverRepo: discoverRepo,
      diamondRepo: diamondRepo,
      syncBalance: syncBalance,
      onNeedsRecharge: openRecharge,
      onSuccess: (gift) {
        if (!context.mounted) return;
        unawaited(RingtoneService.instance.playGiftTone());
        AppToast.show(
          context,
          message: AppStrings.giftSentToast(gift.emoji, gift.label),
          icon: Icons.card_giftcard_rounded,
          iconColor: AppColors.pinkDeep,
          iconBackground: AppColors.pinkTint,
          bottomInset: AppDimensions.lg,
        );
      },
    ),
  );
}

class _SendGiftSheet extends StatefulWidget {
  const _SendGiftSheet({
    required this.partnerId,
    required this.partnerName,
    required this.initialBalance,
    required this.discoverRepo,
    required this.diamondRepo,
    required this.syncBalance,
    required this.onNeedsRecharge,
    required this.onSuccess,
  });

  final String partnerId;
  final String partnerName;
  final int? initialBalance;
  final DiscoverRepository discoverRepo;
  final DiamondRepository diamondRepo;
  final void Function(int balance) syncBalance;
  final Future<void> Function() onNeedsRecharge;
  final void Function(GiftItem gift) onSuccess;

  @override
  State<_SendGiftSheet> createState() => _SendGiftSheetState();
}

class _SendGiftSheetState extends State<_SendGiftSheet> {
  String _selectedId = kPartnerGifts.first.id;
  bool _sending = false;
  late int? _balance = widget.initialBalance;
  String? _errorMessage;

  GiftItem get _selectedGift => kPartnerGifts.firstWhere(
    (g) => g.id == _selectedId,
    orElse: () => kPartnerGifts.first,
  );

  Future<void> _send() async {
    if (_sending) return;
    final gift = _selectedGift;
    setState(() {
      _sending = true;
      _errorMessage = null;
    });
    try {
      // Check current balance via GET /api/diamonds/balance before sending.
      final balanceRes = await widget.diamondRepo.getBalance();
      widget.syncBalance(balanceRes.diamondBalance);
      if (!mounted) return;
      setState(() => _balance = balanceRes.diamondBalance);

      if (balanceRes.diamondBalance < gift.diamonds) {
        Navigator.of(context).pop();
        await widget.onNeedsRecharge();
        return;
      }

      final result = await widget.discoverRepo.sendGift(
        partnerId: widget.partnerId,
        giftId: gift.id,
      );
      if (result.hasDiamondBalance) {
        widget.syncBalance(result.diamondBalance);
      } else {
        try {
          final fresh = await widget.diamondRepo.getBalance();
          widget.syncBalance(fresh.diamondBalance);
        } catch (_) {}
      }
      if (!mounted) return;
      AnalyticsService.instance.logEvent(AnalyticsEvents.giftSent, {
        'diamonds': gift.diamonds,
      });
      FacebookEvents.instance.giftSent(
        giftId: gift.id,
        diamonds: gift.diamonds,
        partnerId: widget.partnerId,
      );
      Navigator.of(context).pop();
      widget.onSuccess(result.gift ?? gift);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 401) {
        Navigator.of(context).pop();
        return;
      }
      if (e.statusCode == 402) {
        Navigator.of(context).pop();
        await widget.onNeedsRecharge();
        return;
      }
      FacebookEvents.instance.giftFailed();
      setState(() {
        _sending = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      FacebookEvents.instance.giftFailed();
      setState(() {
        _sending = false;
        _errorMessage = AppStrings.somethingWentWrong;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.partnerName.trim();
    return PopScope(
      canPop: !_sending,
      child: Container(
        key: const ValueKey('send-gift-sheet'),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppDimensions.radiusXl),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.lg,
              AppDimensions.md,
              AppDimensions.lg,
              AppDimensions.xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusPill,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppDimensions.md),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name.isEmpty
                                ? AppStrings.sendGiftTitle
                                : '${AppStrings.sendGiftTitle} · $name',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.sectionTitle,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppStrings.sendGiftSubtitle,
                            style: AppTypography.caption,
                          ),
                        ],
                      ),
                    ),
                    if (_balance != null) ...[
                      const SizedBox(width: AppDimensions.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.pinkTint,
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusPill,
                          ),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CoinIcon(size: 16),
                            const SizedBox(width: 4),
                            Text(
                              DiamondPackageModel.groupThousands('$_balance'),
                              key: const ValueKey('gift-sheet-balance'),
                              style: AppTypography.bodyBold.copyWith(
                                color: AppColors.heading,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppDimensions.lg),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: kPartnerGifts.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: AppDimensions.md,
                    crossAxisSpacing: AppDimensions.md,
                    // Fits its text on narrow phones and with large text too.
                    mainAxisExtent:
                        30 + MediaQuery.textScalerOf(context).scale(106),
                  ),
                  itemBuilder: (_, i) {
                    final gift = kPartnerGifts[i];
                    final selected = gift.id == _selectedId;
                    return _GiftCard(
                      gift: gift,
                      selected: selected,
                      disabled: _sending,
                      onTap: () => setState(() {
                        _selectedId = gift.id;
                        _errorMessage = null;
                      }),
                    );
                  },
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: AppDimensions.md),
                  Container(
                    key: const ValueKey('gift-send-error'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimensions.md,
                      vertical: AppDimensions.sm,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.pinkTint,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusMd,
                      ),
                      border: Border.all(color: AppColors.pink),
                    ),
                    child: Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: AppTypography.caption.copyWith(
                        color: AppColors.pinkDeep,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: AppDimensions.lg),
                PrimaryButton(
                  key: const ValueKey('gift-send-button'),
                  label: AppStrings.sendGiftAction,
                  icon: Icons.card_giftcard_rounded,
                  isLoading: _sending,
                  onPressed: _sending ? null : _send,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GiftCard extends StatelessWidget {
  const _GiftCard({
    required this.gift,
    required this.selected,
    required this.disabled,
    required this.onTap,
  });

  final GiftItem gift;
  final bool selected;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: ValueKey('gift-option-${gift.id}'),
      onTap: disabled ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(AppDimensions.md),
        decoration: BoxDecoration(
          color: selected ? AppColors.pinkTint : AppColors.surface,
          borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
          border: Border.all(
            color: selected ? AppColors.purpleBright : AppColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(gift.emoji, style: const TextStyle(fontSize: 28)),
            const SizedBox(height: 6),
            Text(
              gift.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTypography.bodyBold.copyWith(
                fontSize: 13.5,
                color: AppColors.heading,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CoinIcon(size: 14),
                const SizedBox(width: 4),
                Text(
                  '${gift.diamonds}',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.purpleBright,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
