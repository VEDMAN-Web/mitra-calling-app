part of 'diamonds_ran_out_dialog.dart';

/// "The Host is Busy" dialog, shown when a Discover card's video icon is
/// tapped and the partner has no video to play. Same card, diamond and
/// option styles as the "Diamonds Ran Out" dialog.
/// - "Get This Host" / "Use Diamonds": closes it and opens the existing
///   Diamond Purchase Dialog (there is no "use diamonds" API yet);
/// - "Choose another Host" and ×: close it, back to Discover.
Future<void> showHostBusyDialog(BuildContext context) async {
  // The screen that opened the dialog (Home), to return to.
  final hostRoute = ModalRoute.of(context);
  final choice = await showDialog<_HostBusyChoice>(
    context: context,
    builder: (_) => const _HostBusyDialog(),
  );
  // One dialog at a time: this one is closed before the purchase opens.
  if (choice == _HostBusyChoice.useDiamonds && context.mounted) {
    await showDiamondPurchaseDialog(context);
  }
  // "Choose another Host": dismiss anything still above Home (another
  // dialog or bottom sheet), then show the existing Discover tab. Switching
  // the tab never pushes a screen, so there is only ever one Discover.
  if (choice == _HostBusyChoice.otherHost && context.mounted) {
    if (hostRoute != null) {
      Navigator.of(context).popUntil((route) => route == hostRoute);
    }
    context.read<HomeBloc>().add(const HomeTabChanged(0));
  }
}

enum _HostBusyChoice { useDiamonds, otherHost, close }

class _HostBusyDialog extends StatelessWidget {
  const _HostBusyDialog();

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    // Ignore a second tap while the dialog is already closing.
    void close(_HostBusyChoice choice) {
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop(choice);
      }
    }

    return Dialog(
      key: const ValueKey('host-busy-dialog'),
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.xxl,
        vertical: AppDimensions.lg,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 400, maxHeight: maxHeight),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppDimensions.radiusXl),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.pinkTint,
                AppColors.surface,
                AppColors.pinkTint,
              ],
              stops: [0, 0.55, 1],
            ),
            border: Border.all(color: AppColors.surface, width: 2),
            boxShadow: [
              BoxShadow(
                color: AppColors.purpleDeep.withValues(alpha: 0.25),
                blurRadius: 30,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Stack(
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.lg,
                  AppDimensions.xxl,
                  AppDimensions.lg,
                  AppDimensions.lg,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _Diamond(size: 76),
                    const SizedBox(height: AppDimensions.md),
                    Text(
                      AppStrings.hostBusyTitle,
                      textAlign: TextAlign.center,
                      style: AppTypography.sectionTitle.copyWith(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: AppColors.title,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.sm),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimensions.lg,
                      ),
                      child: Text(
                        AppStrings.hostBusySubtitle,
                        textAlign: TextAlign.center,
                        style: AppTypography.body.copyWith(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppDimensions.xl),
                    _GetHostOption(
                      onTap: () => close(_HostBusyChoice.useDiamonds),
                    ),
                    const SizedBox(height: AppDimensions.md),
                    _OtherHostOption(
                      onTap: () => close(_HostBusyChoice.otherHost),
                    ),
                  ],
                ),
              ),
              Positioned(
                top: AppDimensions.md,
                right: AppDimensions.md,
                child: Material(
                  color: AppColors.surface,
                  shape: const CircleBorder(),
                  elevation: 2,
                  shadowColor: AppColors.purpleMid.withValues(alpha: 0.3),
                  child: InkWell(
                    key: const ValueKey('host-busy-close'),
                    customBorder: const CircleBorder(),
                    onTap: () => close(_HostBusyChoice.close),
                    child: const SizedBox(
                      width: 36,
                      height: 36,
                      child: Icon(
                        Icons.close_rounded,
                        size: 22,
                        color: AppColors.heading,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Purple card: "Get This Host" with the 1,000-diamond price and the
/// "Use Diamonds" pill.
class _GetHostOption extends StatelessWidget {
  const _GetHostOption({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppDimensions.radiusMd);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [AppColors.purpleMid, AppColors.purpleBright],
        ),
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.purpleMid.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('host-busy-get'),
          borderRadius: radius,
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _OptionContent(
                onDark: true,
                title: AppStrings.hostBusyGet,
                hint: AppStrings.hostBusyGetHint,
                leading: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    shape: BoxShape.circle,
                  ),
                  child: const _Diamond(size: 26),
                ),
                trailing: const Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              Divider(
                height: 1,
                thickness: 1,
                indent: AppDimensions.md,
                endIndent: AppDimensions.md,
                color: Colors.white.withValues(alpha: 0.25),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.md,
                  AppDimensions.sm + 2,
                  AppDimensions.md,
                  AppDimensions.md,
                ),
                child: Row(
                  children: [
                    const _Diamond(size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        AppStrings.hostBusyPrice,
                        style: AppTypography.bodyBold.copyWith(
                          fontSize: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Material(
                      color: AppColors.pinkDeep,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusPill,
                      ),
                      child: InkWell(
                        key: const ValueKey('host-busy-use-diamonds'),
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusPill,
                        ),
                        onTap: onTap,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppDimensions.lg,
                            vertical: AppDimensions.sm,
                          ),
                          child: Text(
                            AppStrings.hostBusyUseDiamonds,
                            style: AppTypography.bodyBold.copyWith(
                              fontSize: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// White card: "Choose another Host" closes the dialog.
class _OtherHostOption extends StatelessWidget {
  const _OtherHostOption({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppDimensions.radiusMd);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: radius,
        border: Border.all(color: AppColors.pinkLight.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: AppColors.purpleMid.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('host-busy-other'),
          borderRadius: radius,
          onTap: onTap,
          child: _OptionContent(
            onDark: false,
            title: AppStrings.hostBusyOther,
            hint: AppStrings.hostBusyOtherHint,
            leading: Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: AppColors.sayHelloBg,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.sync_rounded,
                size: 22,
                color: AppColors.purpleMid,
              ),
            ),
            trailing: const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}
