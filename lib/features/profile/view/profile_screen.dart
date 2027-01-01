import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/analytics/analytics_service.dart';
import '../../../core/facebook/facebook_events.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/router/app_router.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/constants/app_urls.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../core/widgets/coin_icon.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/screen_header.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../data/models/diamond_package_model.dart';
import '../../../data/models/guest_user_model.dart';
import '../../../data/models/profile_menu_item.dart';
import '../../delete_account/view/delete_account_dialog.dart';
import '../../discover/bloc/discover_bloc.dart';
import '../../home/bloc/home_bloc.dart';
import '../../locale/view/language_sheet.dart';
import '../../logout/view/logout_dialog.dart';
import '../../wallet/bloc/diamond_bloc.dart';
import '../../web_view/view/web_view_screen.dart';
import '../bloc/profile_bloc.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _openEdit(BuildContext context) async {
    final bloc = context.read<ProfileBloc>();
    final user = bloc.state.user;
    if (user == null) return;
    final updated = await Navigator.of(context)
        .pushNamed<GuestUserModel>(AppRoutes.editProfile, arguments: user);
    if (updated == null || !context.mounted) return;
    // Show the saved data at once, then re-fetch the latest from the API.
    bloc
      ..add(ProfileUserUpdated(updated))
      ..add(const ProfileLoaded(silent: true));
    AppToast.show(
      context,
      message: AppStrings.profileUpdated,
      icon: Icons.check_circle_rounded,
      iconColor: AppColors.onlineText,
      iconBackground: const Color(0xFFE3F7EB),
    );
  }

  void _openWebView(BuildContext context, String title, String url) {
    Navigator.of(context).pushNamed(
      AppRoutes.webView,
      arguments: WebViewArgs(title: title, url: url),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Fetch the latest profile each time this tab is opened.
    return BlocListener<HomeBloc, HomeState>(
      listenWhen: (a, b) => a.tabIndex != b.tabIndex && b.tabIndex == 4,
      listener: (context, _) =>
          context.read<ProfileBloc>().add(const ProfileLoaded(silent: true)),
      child: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    return SoftBackdrop(
      child: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          // Room for the floating bottom bar.
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ScreenHeader(
                title: AppStrings.profileTitle,
                subtitle: AppStrings.profileSubtitle,
              ),
              BlocBuilder<ProfileBloc, ProfileState>(
                buildWhen: (a, b) =>
                    a.status != b.status ||
                    a.user != b.user ||
                    a.totalFavorites != b.totalFavorites ||
                    a.errorMessage != b.errorMessage,
                builder: (context, state) => switch (state.status) {
                  ProfileStatus.loading => const _AccountSkeleton(),
                  ProfileStatus.failure => _AccountError(
                    message: state.errorMessage ?? '',
                    onRetry: () =>
                        context.read<ProfileBloc>().add(const ProfileLoaded()),
                  ),
                  ProfileStatus.success => _AccountSection(
                    user: state.user!,
                    totalFavorites: state.totalFavorites,
                  ),
                },
              ),
              const SizedBox(height: AppDimensions.md),
              BlocBuilder<ProfileBloc, ProfileState>(
                builder: (context, state) => Container(
                  margin: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.lg,
                  ),
                  decoration: _cardDecoration(),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final (i, item) in state.menuItems.indexed)
                        FadeSlideIn(
                          delay: Duration(milliseconds: 80 + i * 35),
                          child: _MenuTile(
                            item: item,
                            isLast: i == state.menuItems.length - 1,
                            onTap: () {
                              AnalyticsService.instance.menuSelected(
                                item.type.name,
                              );
                              FacebookEvents.instance.profileMenuOpened(
                                item.type.name,
                              );
                              if (item.type == ProfileMenuType.coinsPayments) {
                                context.read<HomeBloc>().add(
                                  const HomeTabChanged(3),
                                );
                              } else if (item.type ==
                                  ProfileMenuType.walletHistory) {
                                Navigator.of(
                                  context,
                                ).pushNamed(AppRoutes.walletHistory);
                              } else if (item.type ==
                                  ProfileMenuType.blockedPartners) {
                                Navigator.of(
                                  context,
                                ).pushNamed(AppRoutes.blockedPartners);
                              } else if (item.type ==
                                  ProfileMenuType.editProfile) {
                                _openEdit(context);
                              } else if (item.type ==
                                  ProfileMenuType.language) {
                                showLanguageSheet(context);
                              } else if (item.type == ProfileMenuType.logout) {
                                showLogoutDialog(context);
                              } else if (item.type ==
                                  ProfileMenuType.deleteAccount) {
                                showDeleteAccountDialog(context);
                              } else if (item.type ==
                                  ProfileMenuType.privacyPolicy) {
                                _openWebView(
                                  context,
                                  item.title,
                                  AppUrls.privacyPolicy,
                                );
                              } else if (item.type ==
                                  ProfileMenuType.termsConditions) {
                                _openWebView(
                                  context,
                                  item.title,
                                  AppUrls.termsConditions,
                                );
                              } else if (item.type ==
                                  ProfileMenuType.helpSupport) {
                                _openWebView(
                                  context,
                                  item.title,
                                  AppUrls.helpSupport,
                                );
                              }
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppDimensions.lg),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _openFavorites(BuildContext context) async {
  final profileBloc = context.read<ProfileBloc>();
  final discoverBloc = context.read<DiscoverBloc>();
  final changes = await Navigator.of(context)
      .pushNamed<Map<String, bool>>(AppRoutes.favorites);
  // Keep the Discover hearts in sync and refresh the count.
  changes?.forEach((id, isFavorited) {
    discoverBloc.add(FavoriteSynced(id, isFavorited));
  });
  profileBloc.add(const ProfileLoaded(silent: true));
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _formatDate(DateTime? d) {
  if (d == null) return '—';
  final l = d.toLocal();
  return '${l.day} ${_months[l.month - 1]} ${l.year}';
}

BoxDecoration _cardDecoration() => Glass.card();

/// The account from `GET /api/users/me`, as cards.
class _AccountSection extends StatelessWidget {
  const _AccountSection({required this.user, required this.totalFavorites});

  final GuestUserModel user;
  final int totalFavorites;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.lg),
      child: Column(
        children: [
          FadeSlideIn(child: _GuestHeader(user: user)),
          const SizedBox(height: AppDimensions.md),
          FadeSlideIn(
            delay: const Duration(milliseconds: 80),
            child: Row(
              children: [
                Expanded(
                  child: _ProfileDiamondStatCard(
                    fallbackBalance: user.diamondBalance,
                  ),
                ),
                const SizedBox(width: AppDimensions.md),
                Expanded(
                  child: _StatCard(
                    key: const ValueKey('stat-favorites'),
                    leading: const _IconBadge(
                      icon: Icons.favorite_rounded,
                      color: AppColors.pinkDeep,
                    ),
                    value: '$totalFavorites',
                    label: AppStrings.favoritesLabel,
                    onTap: () => _openFavorites(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.md),
          FadeSlideIn(
            delay: const Duration(milliseconds: 150),
            child: _DetailsCard(user: user),
          ),
        ],
      ),
    );
  }
}

/// The account's live diamond balance card. Uses Home's shared [DiamondBloc]
/// when present so purchases, gifts, and live call deductions update here
/// immediately; falls back to `user.diamondBalance` before the first load (or
/// when mounted standalone in tests).
class _ProfileDiamondStatCard extends StatelessWidget {
  const _ProfileDiamondStatCard({required this.fallbackBalance});

  final int fallbackBalance;

  @override
  Widget build(BuildContext context) {
    DiamondBloc? diamondBloc;
    try {
      diamondBloc = context.read<DiamondBloc>();
    } catch (_) {
      diamondBloc = null;
    }
    if (diamondBloc == null) {
      return _StatCard(
        key: const ValueKey('stat-coins'),
        leading: const CoinIcon(size: 26),
        value: DiamondPackageModel.groupThousands('$fallbackBalance'),
        label: AppStrings.coinBalanceLabel,
      );
    }
    return BlocBuilder<DiamondBloc, DiamondState>(
      buildWhen: (a, b) =>
          a.balance != b.balance || a.balanceStatus != b.balanceStatus,
      builder: (context, diamondState) {
        final balance =
            diamondState.balanceStatus == DiamondBalanceStatus.success
            ? diamondState.balance
            : fallbackBalance;
        return _StatCard(
          key: const ValueKey('stat-coins'),
          leading: const CoinIcon(size: 26),
          value: DiamondPackageModel.groupThousands('$balance'),
          label: AppStrings.coinBalanceLabel,
        );
      },
    );
  }
}

class _GuestHeader extends StatelessWidget {
  const _GuestHeader({required this.user});

  final GuestUserModel user;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppDimensions.lg),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFF63AD), AppColors.purpleBright],
              ),
            ),
            child: Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                color: AppColors.sayHelloBg,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
              ),
              clipBehavior: Clip.antiAlias,
              child: user.displayImageUrl != null
                  ? NetworkImageFallback(
                      key: const ValueKey('profile-photo'),
                      url: user.displayImageUrl,
                    )
                  : const Center(
                      child: Text('🙂', style: TextStyle(fontSize: 38)),
                    ),
            ),
          ),
          const SizedBox(width: AppDimensions.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name.isEmpty ? AppStrings.guestName : user.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.sectionTitle.copyWith(
                    fontSize: 21,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: AppDimensions.sm,
                  runSpacing: AppDimensions.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.sayHelloBg,
                        gradient: user.isGuest ? null : AppColors.goldGradient,
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusPill,
                        ),
                      ),
                      child: Text(
                        user.isGuest
                            ? AppStrings.guestBadge
                            : AppStrings.memberBadge,
                        style: AppTypography.caption.copyWith(
                          color: user.isGuest
                              ? AppColors.sayHelloText
                              : AppColors.onGold,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (user.age != null)
                      Text(
                        '${AppStrings.ageShort} ${user.age}',
                        key: const ValueKey('profile-age'),
                        style: AppTypography.caption.copyWith(fontSize: 13),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 15, color: color),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    super.key,
    required this.leading,
    required this.value,
    required this.label,
    this.onTap,
  });

  final Widget leading;
  final String value;
  final String label;

  /// When set, the card is tappable and shows a chevron.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: const EdgeInsets.all(AppDimensions.lg),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              leading,
              const Spacer(),
              if (onTap != null)
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: AppColors.textSecondary,
                ),
            ],
          ),
          const SizedBox(height: AppDimensions.sm),
          Text(
            value,
            style: AppTypography.sectionTitle.copyWith(
              color: AppColors.heading,
              fontSize: 26,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: AppTypography.caption),
          ),
        ],
      ),
    );
    if (onTap == null) return card;
    return PressableScale(onTap: onTap, child: card);
  }
}

class _DetailsCard extends StatelessWidget {
  const _DetailsCard({required this.user});

  final GuestUserModel user;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.lg,
        vertical: AppDimensions.sm,
      ),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          _DetailRow(
            icon: Icons.person_outline_rounded,
            label: AppStrings.accountTypeLabel,
            value: user.isGuest
                ? AppStrings.guestBadge
                : AppStrings.memberBadge,
          ),
          const Divider(height: 1, color: AppColors.divider),
          _DetailRow(
            icon: Icons.calendar_month_outlined,
            label: AppStrings.memberSinceLabel,
            value: _formatDate(user.createdAt),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppDimensions.md),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.sayHelloBg,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, size: 19, color: AppColors.sayHelloText),
          ),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTypography.caption),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyBold.copyWith(fontSize: 14.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountSkeleton extends StatelessWidget {
  const _AccountSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: Padding(
        key: const ValueKey('profile-skeleton'),
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.pagePadding,
        ),
        child: Column(
          children: [
            const ShimmerBox(
              width: double.infinity,
              height: 114,
              radius: AppDimensions.radiusLg,
            ),
            const SizedBox(height: AppDimensions.md),
            const Row(
              children: [
                Expanded(child: ShimmerBox(height: 108, radius: 22)),
                SizedBox(width: AppDimensions.md),
                Expanded(child: ShimmerBox(height: 108, radius: 22)),
              ],
            ),
            const SizedBox(height: AppDimensions.md),
            const ShimmerBox(height: 190, radius: 22),
          ],
        ),
      ),
    );
  }
}

class _AccountError extends StatelessWidget {
  const _AccountError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.pagePadding,
      ),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppDimensions.xl),
        decoration: _cardDecoration(),
        child: Column(
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 44,
              color: AppColors.pinkSoft,
            ),
            const SizedBox(height: AppDimensions.md),
            Text(
              AppStrings.profileLoadFailed,
              style: AppTypography.bodyBold.copyWith(
                color: AppColors.packButton,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.caption,
            ),
            const SizedBox(height: AppDimensions.lg),
            SizedBox(
              width: 160,
              child: PrimaryButton(label: AppStrings.retry, onPressed: onRetry),
            ),
          ],
        ),
      ),
    );
  }
}

/// One row of the menu card.
class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.item,
    required this.onTap,
    required this.isLast,
  });

  final ProfileMenuItem item;
  final VoidCallback onTap;

  /// No divider under the last row.
  final bool isLast;

  IconData get _icon => switch (item.type) {
    ProfileMenuType.editProfile => Icons.edit_outlined,
    ProfileMenuType.coinsPayments => Icons.diamond_outlined,
    ProfileMenuType.walletHistory => Icons.receipt_long_rounded,
    ProfileMenuType.blockedPartners => Icons.block_rounded,
    ProfileMenuType.safetyPrivacy => Icons.shield_outlined,
    ProfileMenuType.language => Icons.language_rounded,
    ProfileMenuType.privacyPolicy => Icons.lock_outline_rounded,
    ProfileMenuType.termsConditions => Icons.description_outlined,
    ProfileMenuType.helpSupport => Icons.support_agent_rounded,
    ProfileMenuType.logout => Icons.logout_rounded,
    ProfileMenuType.deleteAccount => Icons.delete_outline_rounded,
  };

  /// Leaving the account stands out in red.
  bool get _leaving =>
      item.type == ProfileMenuType.logout ||
      item.type == ProfileMenuType.deleteAccount;

  @override
  Widget build(BuildContext context) {
    const red = Color(0xFFB3123B);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: AppDimensions.lg),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: isLast
              ? null
              : const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppColors.divider)),
                ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _leaving
                      ? const Color(0xFFFFE9EE)
                      : AppColors.sayHelloBg,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  _icon,
                  size: 20,
                  color: _leaving ? red : AppColors.sayHelloText,
                ),
              ),
              const SizedBox(width: AppDimensions.md),
              Expanded(
                child: Text(
                  item.title,
                  style: AppTypography.bodyBold.copyWith(
                    fontSize: 15,
                    color: _leaving ? red : null,
                  ),
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
