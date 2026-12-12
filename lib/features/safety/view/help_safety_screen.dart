import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/avatars.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/shimmer_loading.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/blocked_user.dart';
import '../../../data/repositories/partner_repository.dart';
import '../bloc/blocked_users_bloc.dart';

/// Help & safety: how to report or block someone, and the list of users the
/// partner has blocked (with Unblock).
class HelpSafetyScreen extends StatelessWidget {
  const HelpSafetyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) =>
          BlockedUsersBloc(repository: ctx.read<PartnerRepository>())
            ..add(const BlockedUsersStarted()),
      child: BlocListener<BlockedUsersBloc, BlockedUsersState>(
        listenWhen: (p, c) => p.noticeId != c.noticeId && c.notice != null,
        listener: (context, state) => AppSnackbar.show(
          context,
          state.notice!,
          isError: state.noticeIsError,
        ),
        child: Scaffold(
          body: LightBackground(
            child: SafeArea(
              bottom: false,
              child: ContentWidth(
                child: Column(
                  children: [
                    const PartnerAppBar(title: AppStrings.helpSafety),
                    Expanded(
                      child: BlocBuilder<BlockedUsersBloc, BlockedUsersState>(
                        builder: (context, state) => _Body(state: state),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.state});

  final BlockedUsersState state;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<BlockedUsersBloc>();
    if (state.status == BlockedUsersStatus.loading) {
      return const _Skeleton();
    }
    if (state.status == BlockedUsersStatus.failure) {
      return ErrorRetryView(
        message: state.error ?? AppStrings.loadFailed,
        onRetry: () => bloc.add(const BlockedUsersStarted()),
      );
    }
    return RefreshIndicator(
      onRefresh: () async {
        bloc.add(const BlockedUsersStarted());
        await bloc.stream.firstWhere(
          (s) => s.status != BlockedUsersStatus.loading,
        );
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.pagePadding,
          AppDimensions.sm,
          AppDimensions.pagePadding,
          AppDimensions.xxl,
        ),
        children: [
          const _InfoCard(),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(
                child: Text(
                  AppStrings.blockedUsers,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.heading,
                  ),
                ),
              ),
              if (state.users.isNotEmpty)
                Text(
                  '${state.users.length}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (state.users.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: EmptyStateView(
                message: AppStrings.noBlockedUsers,
                emoji: '🛡️',
              ),
            )
          else
            for (final user in state.users) ...[
              _BlockedTile(
                user: user,
                busy: state.busyUserId == user.id,
                disabled: state.busyUserId != null,
                onUnblock: () => _confirmUnblock(context, user),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }

  Future<void> _confirmUnblock(BuildContext context, BlockedUser user) async {
    final bloc = context.read<BlockedUsersBloc>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(AppStrings.unblockTitle),
        content: Text(AppStrings.unblockMessage(user.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(AppStrings.unblock),
          ),
        ],
      ),
    );
    if (ok == true) bloc.add(BlockedUserUnblocked(user.id));
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.iconTint,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('🛟', style: TextStyle(fontSize: 22)),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              AppStrings.safetyInfo,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: AppColors.heading,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BlockedTile extends StatelessWidget {
  const _BlockedTile({
    required this.user,
    required this.busy,
    required this.disabled,
    required this.onUnblock,
  });

  final BlockedUser user;
  final bool busy;
  final bool disabled;
  final VoidCallback onUnblock;

  @override
  Widget build(BuildContext context) {
    final photo = RingAvatar.imageFor(url: user.avatarUrl);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          ClipOval(
            child: SizedBox.square(
              dimension: 44,
              child: photo == null
                  ? LetterAvatar(name: user.name, size: 44)
                  : Image(
                      image: photo,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          LetterAvatar(name: user.name, size: 44),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.heading,
                  ),
                ),
                if (user.blockedAt != null)
                  Text(
                    AppStrings.blockedOn(Formatters.date(user.blockedAt!)),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PressableScale(
            key: Key('unblock-${user.id}'),
            onTap: disabled ? null : onUnblock,
            child: Opacity(
              opacity: disabled && !busy ? 0.5 : 1,
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.iconTint,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
                ),
                child: busy
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text(
                        AppStrings.unblock,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.purpleMid,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.pagePadding,
          AppDimensions.sm,
          AppDimensions.pagePadding,
          AppDimensions.xxl,
        ),
        children: const [
          ShimmerBox(height: 76, radius: AppDimensions.radiusMd),
          SizedBox(height: 22),
          ShimmerBox(width: 130, height: 18, radius: 8),
          SizedBox(height: 12),
          ShimmerBox(height: 68, radius: AppDimensions.radiusMd),
          SizedBox(height: 10),
          ShimmerBox(height: 68, radius: AppDimensions.radiusMd),
          SizedBox(height: 10),
          ShimmerBox(height: 68, radius: AppDimensions.radiusMd),
        ],
      ),
    );
  }
}
