import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/app_bottom_sheet_container.dart';
import '../../../core/widgets/outline_pill_button.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../data/models/permission_item.dart';
import '../../../data/repositories/permission_repository.dart';
import '../bloc/permissions_bloc.dart';

Future<void> showPermissionsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => BlocProvider(
      create: (ctx) =>
          PermissionsBloc(repository: ctx.read<PermissionRepository>())
            ..add(const PermissionsLoaded()),
      child: const _PermissionsSheet(),
    ),
  );
}

class _PermissionsSheet extends StatefulWidget {
  const _PermissionsSheet();

  @override
  State<_PermissionsSheet> createState() => _PermissionsSheetState();
}

class _PermissionsSheetState extends State<_PermissionsSheet>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  /// The sheet's open animation, watched until it completes.
  Animation<double>? _openAnimation;
  bool _autoStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_autoStarted || _openAnimation != null) return;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.isCompleted) {
      _autoStart();
    } else {
      _openAnimation = animation..addStatusListener(_onOpenStatus);
    }
  }

  void _onOpenStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _autoStart();
  }

  /// Once the sheet is fully shown, the permission flow starts by itself:
  /// no "Continue" / "Not now" tap is needed.
  void _autoStart() {
    _openAnimation?.removeStatusListener(_onOpenStatus);
    if (_autoStarted || !mounted) return;
    _autoStarted = true;
    context.read<PermissionsBloc>().add(const PermissionsAutoStarted());
  }

  @override
  void dispose() {
    _openAnimation?.removeStatusListener(_onOpenStatus);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Lets the bloc detect the user coming back from system Settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    context.read<PermissionsBloc>().add(PermissionsLifecycleChanged(state));
  }

  static IconData _icon(PermissionType t) => switch (t) {
    PermissionType.camera => Icons.photo_camera_rounded,
    PermissionType.microphone => Icons.mic_rounded,
    PermissionType.notifications => Icons.notifications_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return BlocListener<PermissionsBloc, PermissionsState>(
      listenWhen: (previous, current) =>
          previous.phase != current.phase &&
          current.phase == PermissionsPhase.completed,
      listener: (context, _) => Navigator.of(context).pop(),
      child: _content(context),
    );
  }

  Widget _content(BuildContext context) {
    return AppBottomSheetContainer(
      bottomPadding: AppDimensions.xs,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: AppDimensions.md),
          Text(
            AppStrings.permissionsTitle,
            style: AppTypography.sectionTitle.copyWith(
              color: AppColors.title,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppDimensions.md),
          BlocBuilder<PermissionsBloc, PermissionsState>(
            builder: (context, state) => Column(
              children: [
                for (final item in state.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppDimensions.sm),
                    child: _PermissionTile(
                      item: item,
                      icon: _icon(item.type),
                      onChanged: (v) => context.read<PermissionsBloc>().add(
                        PermissionToggled(item.type, v),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.sm),
          BlocBuilder<PermissionsBloc, PermissionsState>(
            buildWhen: (a, b) => a.phase != b.phase,
            builder: (context, state) => Column(
              children: [
                PrimaryButton(
                  label: AppStrings.continueLabel,
                  height: OutlinePillButton.height,
                  borderRadius: 14,
                  isLoading: state.isBusy,
                  onPressed: () => context.read<PermissionsBloc>().add(
                    const PermissionsAllowPressed(),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimensions.lg,
                      vertical: 10,
                    ),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: state.isBusy
                      ? null
                      : () => context.read<PermissionsBloc>().add(
                          const PermissionsDenyPressed(),
                        ),
                  child: Text(
                    AppStrings.notNow,
                    style: AppTypography.bodyBold.copyWith(
                      color: AppColors.title,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.item,
    required this.icon,
    required this.onChanged,
  });

  final PermissionItem item;
  final IconData icon;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd - 2),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.purpleMid.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFBE4F6), Color(0xFFEBDDFB)],
              ),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Icon(icon, size: 19, color: AppColors.purpleBright),
          ),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Text(
              item.title,
              style: AppTypography.bodyBold.copyWith(
                fontSize: 14,
                color: AppColors.heading,
              ),
            ),
          ),
          // A slightly smaller, lighter switch.
          SizedBox(
            width: 42,
            height: 26,
            child: FittedBox(
              child: Switch(
                value: item.enabled,
                onChanged: onChanged,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                activeThumbColor: Colors.white,
                activeTrackColor: AppColors.pinkDeep,
                inactiveThumbColor: Colors.white,
                inactiveTrackColor: const Color(0xFFDCD3E6),
                trackOutlineColor: const WidgetStatePropertyAll(
                  Colors.transparent,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
