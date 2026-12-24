import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/analytics/analytics_service.dart';
import '../../../core/facebook/facebook_events.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/network/chat_log.dart';
import '../../../core/widgets/coin_chip.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/mitra_logo.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../core/widgets/soft_button.dart';
import '../../../core/widgets/status_indicator.dart';
import '../../../data/models/profile_media.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/diamond_repository.dart';
import '../../chat_details/open_partner_chat.dart';
import '../../discover/view/favorite_toast.dart';
import '../../discover/view/partner_offline_dialog.dart';
import '../../gift/view/send_gift_sheet.dart';
import '../../home/home_actions.dart';
import '../../partner_safety/view/partner_safety_sheet.dart';
import '../../video_call/view/call_limit_dialog.dart';
import '../../../core/payments/payment_checkout.dart';
import '../../wallet/bloc/diamond_bloc.dart';
import '../bloc/profile_details_bloc.dart';
import 'profile_media_carousel.dart';

/// Hero tag shared with the Discover grid card image.
String profileHeroTag(String profileId) => 'profile-image-$profileId';

/// Corner radius at the bottom of the photo.
const double _mediaRadius = AppDimensions.radiusXl;

/// Height of the fixed Message / Call Me bar (used to place toasts above it).
const double _bottomBarHeight =
    AppDimensions.lg + AppDimensions.buttonHeight + AppDimensions.md;

class ProfileDetailsScreen extends StatelessWidget {
  const ProfileDetailsScreen({super.key, required this.profile});

  final ProfileModel profile;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (ctx) => ProfileDetailsBloc(
            profile: profile,
            repository: ctx.read<DiscoverRepository>(),
            statusChanges: ctx.read<DiscoverRepository>().partnerStatusChanges,
            reconnected: ctx.read<DiscoverRepository>().reconnected,
          )..add(const ProfileDetailsRequested()),
        ),
        BlocProvider(
          create: (ctx) {
            final repo = ctx.read<DiamondRepository>();
            return DiamondBloc(
              repository: repo,
              checkout: ctx.read<PaymentCheckout>(),
            )..add(DiamondBalanceRequested(silent: repo.latestBalance != null));
          },
        ),
      ],
      child: const _ProfileDetailsView(),
    );
  }
}

class _ProfileDetailsView extends StatefulWidget {
  const _ProfileDetailsView();

  @override
  State<_ProfileDetailsView> createState() => _ProfileDetailsViewState();
}

class _ProfileDetailsViewState extends State<_ProfileDetailsView> {
  bool _popping = false;

  /// Every way of leaving (back button, system back, swipe) ends here so the
  /// Discover grid gets the final favorite state.
  Future<void> _leave() async {
    if (_popping) return;
    _popping = true;
    final bloc = context.read<ProfileDetailsBloc>();
    await bloc.settle();
    if (!mounted) return;
    Navigator.of(context).pop(bloc.state.profile);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        // Light status-bar icons over the purple header.
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
        ),
        child: BlocConsumer<ProfileDetailsBloc, ProfileDetailsState>(
          listenWhen: (a, b) => a.toast != b.toast && b.toast != null,
          listener: (context, state) => showFavoriteToast(
            context,
            state.toast!,
            bottomInset: _bottomBarHeight,
          ),
          builder: (context, state) {
            final p = state.profile;
            return Scaffold(
              backgroundColor: AppColors.surface,
              body: Column(
                children: [
                  const _AppHeader(),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _MediaHeader(
                            profile: p,
                            status: state.status,
                            onBack: _leave,
                            onFavorite: () => context
                                .read<ProfileDetailsBloc>()
                                .add(const ProfileFavoriteToggled()),
                            onMore: () => showPartnerSafetySheet(
                              context,
                              partnerId: p.id,
                              partnerName: p.name,
                            ),
                          ),
                          switch (state.status) {
                            ProfileDetailsStatus.loaded => _Content(profile: p),
                            ProfileDetailsStatus.loading =>
                              const _ContentShimmer(),
                            ProfileDetailsStatus.failure => _ContentError(
                              message: state.errorMessage,
                              onRetry: () => context
                                  .read<ProfileDetailsBloc>()
                                  .add(const ProfileDetailsRequested()),
                            ),
                          },
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: _BottomActions(profile: p),
            );
          },
        ),
      ),
    );
  }
}

/// The app's purple top bar: Crush Calls logo and the Diamond balance chip.
/// Same chip, icon, spacing and tap-to-buy behavior as the Discover header;
/// scoped with its own [DiamondBloc] since this screen is pushed on top of
/// Home and doesn't share Home's instance.
class _AppHeader extends StatelessWidget {
  const _AppHeader();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.headerGradient),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: AppDimensions.headerHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppDimensions.lg),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const MitraLogo(fontSize: 24),
                BlocBuilder<DiamondBloc, DiamondState>(
                  buildWhen: (a, b) => a.balance != b.balance,
                  builder: (context, state) => CoinChip(
                    coins: state.balance,
                    onTap: () async {
                      final diamonds = context.read<DiamondBloc>();
                      await showDiamondPurchaseDialog(context);
                      if (!diamonds.isClosed) {
                        diamonds.add(
                          const DiamondBalanceRequested(silent: true),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

double _mediaHeight(BuildContext context) =>
    (MediaQuery.sizeOf(context).width * 1.18).clamp(320.0, 560.0);

/// Full-width media carousel, rounded at the bottom, with the back and
/// favorite buttons on top.
class _MediaHeader extends StatelessWidget {
  const _MediaHeader({
    required this.profile,
    required this.status,
    required this.onBack,
    required this.onFavorite,
    required this.onMore,
  });

  final ProfileModel profile;
  final ProfileDetailsStatus status;
  final VoidCallback onBack;
  final VoidCallback onFavorite;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(
        bottom: Radius.circular(_mediaRadius),
      ),
      child: SizedBox(
        height: _mediaHeight(context),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The photo stays under the carousel: it is the Hero image and
            // the media placeholder while the details load.
            Hero(
              tag: profileHeroTag(profile.id),
              child: NetworkImageFallback(url: profile.imageUrl),
            ),
            if (status == ProfileDetailsStatus.loaded)
              ProfileMediaCarousel(
                media: profile.media,
                poster: NetworkImageFallback(url: profile.imageUrl),
                indicatorBottom: AppDimensions.lg,
              ),
            Positioned(
              top: AppDimensions.md,
              left: AppDimensions.md,
              right: AppDimensions.md,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _CircleIconButton(
                    icon: Icons.arrow_back_rounded,
                    onPressed: onBack,
                  ),
                  Row(
                    children: [
                      // Shown once the details API reports the real state.
                      if (status == ProfileDetailsStatus.loaded)
                        _CircleIconButton(
                          key: const ValueKey('details-favorite'),
                          icon: profile.isFavorited
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          iconColor: profile.isFavorited
                              ? AppColors.pink
                              : Colors.white,
                          onPressed: onFavorite,
                        ),
                      const SizedBox(width: AppDimensions.sm),
                      _CircleIconButton(
                        key: const ValueKey('details-more'),
                        icon: Icons.more_vert_rounded,
                        onPressed: onMore,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.iconColor = Colors.white,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.35),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(icon, size: 21, color: iconColor),
        ),
      ),
    );
  }
}

/// Padding shared by the content below the photo.
const EdgeInsets _contentPadding = EdgeInsets.fromLTRB(
  AppDimensions.pagePadding,
  AppDimensions.xl,
  AppDimensions.pagePadding,
  AppDimensions.xxl,
);

/// Name, status and the profile sections below the photo.
class _Content extends StatelessWidget {
  const _Content({required this.profile});

  final ProfileModel profile;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: _contentPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FadeSlideIn(
            delay: const Duration(milliseconds: 100),
            child: _NameRow(profile: profile),
          ),
          if (profile.hasCallPricing) ...[
            const SizedBox(height: AppDimensions.xl),
            FadeSlideIn(
              delay: const Duration(milliseconds: 150),
              child: _CallRateSection(profile: profile),
            ),
          ],
          const SizedBox(height: AppDimensions.xl),
          FadeSlideIn(
            delay: const Duration(milliseconds: 200),
            child: _AboutSection(bio: profile.bio),
          ),
          if (profile.languages.isNotEmpty) ...[
            const SizedBox(height: AppDimensions.xl),
            FadeSlideIn(
              delay: const Duration(milliseconds: 260),
              child: _LanguagesSection(languages: profile.languages),
            ),
          ],
        ],
      ),
    );
  }
}

/// Name (and ID) on the left, online status on the right.
class _NameRow extends StatelessWidget {
  const _NameRow({required this.profile});

  final ProfileModel profile;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                profile.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.sectionTitle.copyWith(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.heading,
                ),
              ),
              const SizedBox(height: 2),
              Text(profile.displayId, style: AppTypography.caption),
            ],
          ),
        ),
        const SizedBox(width: AppDimensions.md),
        StatusPill(isOnline: profile.isOnline),
      ],
    );
  }
}

/// Section title with its icon ("About Me", "Languages", ...).
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.purpleBright),
        const SizedBox(width: AppDimensions.sm),
        Expanded(
          child: Text(
            title,
            style: AppTypography.sectionTitle.copyWith(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: AppColors.title,
            ),
          ),
        ),
      ],
    );
  }
}

class _AboutSection extends StatelessWidget {
  const _AboutSection({required this.bio});

  final String bio;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          icon: Icons.person_rounded,
          title: AppStrings.aboutMe,
        ),
        if (bio.isNotEmpty) ...[
          const SizedBox(height: AppDimensions.md),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.lg,
              vertical: AppDimensions.md + 2,
            ),
            decoration: BoxDecoration(
              color: AppColors.pinkTint,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
            child: Text(
              bio,
              style: AppTypography.body.copyWith(
                color: AppColors.sayHelloText,
                height: 1.5,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _LanguagesSection extends StatelessWidget {
  const _LanguagesSection({required this.languages});

  final List<String> languages;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          icon: Icons.translate_rounded,
          title: AppStrings.languages,
        ),
        const SizedBox(height: AppDimensions.md),
        Wrap(
          spacing: AppDimensions.sm,
          runSpacing: AppDimensions.sm,
          children: [
            for (final language in languages)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.lg,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.pinkTint,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
                  border: Border.all(color: AppColors.sayHelloBg),
                ),
                child: Text(
                  language,
                  style: AppTypography.bodyBold.copyWith(
                    fontSize: 13,
                    color: AppColors.sayHelloText,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Call pricing (only when the API sends it).
class _CallRateSection extends StatelessWidget {
  const _CallRateSection({required this.profile});

  final ProfileModel profile;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          icon: Icons.videocam_rounded,
          title: AppStrings.callAvailability,
        ),
        const SizedBox(height: AppDimensions.md),
        Row(
          children: [
            Expanded(
              child: _RateTile(
                icon: Icons.schedule_rounded,
                value: '${profile.callMinutes}',
                unit: AppStrings.minutesUnit,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.sm,
              ),
              child: Text(AppStrings.forLabel, style: AppTypography.caption),
            ),
            Expanded(
              child: _RateTile(
                icon: Icons.diamond_rounded,
                value: '${profile.callDiamonds}',
                unit: AppStrings.diamonds,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RateTile extends StatelessWidget {
  const _RateTile({
    required this.icon,
    required this.value,
    required this.unit,
  });

  final IconData icon;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.lg,
      ),
      decoration: BoxDecoration(
        color: AppColors.pinkTint,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      child: Column(
        children: [
          Icon(icon, size: 22, color: AppColors.purpleBright),
          const SizedBox(height: AppDimensions.sm),
          Text(
            value,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppColors.heading,
              height: 1,
            ),
          ),
          const SizedBox(height: 4),
          Text(unit, style: AppTypography.caption),
        ],
      ),
    );
  }
}

/// Placeholders matching the name row and sections while details load.
class _ContentShimmer extends StatelessWidget {
  const _ContentShimmer();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: _contentPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Shimmer(
            key: ValueKey('details-header-shimmer'),
            child: Row(
              children: [
                ShimmerBox(width: 150, height: 22),
                Spacer(),
                ShimmerBox(
                  width: 72,
                  height: 26,
                  radius: AppDimensions.radiusPill,
                ),
              ],
            ),
          ),
          SizedBox(height: AppDimensions.xl),
          Shimmer(
            key: ValueKey('details-content-shimmer'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShimmerBox(width: 120, height: 20),
                SizedBox(height: AppDimensions.md),
                ShimmerBox(
                  width: double.infinity,
                  height: 64,
                  radius: AppDimensions.radiusMd,
                ),
                SizedBox(height: AppDimensions.xl),
                ShimmerBox(width: 120, height: 20),
                SizedBox(height: AppDimensions.md),
                Row(
                  children: [
                    ShimmerBox(
                      width: 80,
                      height: 30,
                      radius: AppDimensions.radiusPill,
                    ),
                    SizedBox(width: AppDimensions.sm),
                    ShimmerBox(
                      width: 70,
                      height: 30,
                      radius: AppDimensions.radiusPill,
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

/// Shown below the photo when the details request fails.
class _ContentError extends StatelessWidget {
  const _ContentError({required this.message, required this.onRetry});

  final String? message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final message = this.message;
    return Padding(
      padding: _contentPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(
            icon: Icons.error_outline_rounded,
            title: AppStrings.partnerDetailsLoadFailed,
          ),
          if (message != null && message.isNotEmpty) ...[
            const SizedBox(height: AppDimensions.md),
            Text(
              message,
              style: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: AppDimensions.lg),
          SoftButton(
            key: const ValueKey('details-retry'),
            label: AppStrings.retry,
            icon: Icons.refresh_rounded,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

/// Fixed bottom buttons; stay in place while the profile scrolls.
/// Call: the Discover video icon's call flow. Message: this partner's chat.
class _BottomActions extends StatefulWidget {
  const _BottomActions({required this.profile});

  final ProfileModel profile;

  @override
  State<_BottomActions> createState() => _BottomActionsState();
}

class _BottomActionsState extends State<_BottomActions> {
  /// The chat is being looked up: another tap is ignored.
  bool _openingChat = false;

  ProfileModel get profile => widget.profile;

  /// Exactly what the Discover video icon does (free call, "Diamonds Ran
  /// Out", Host is Busy, call screen, call log...).
  void _call() {
    if (!profile.isOnline) {
      showPartnerOfflineDialog(
        context,
        partnerName: profile.name,
        avatarUrl: profile.selfieUrl,
      );
      return;
    }
    context.read<HomeActions>().startCall(profile);
  }

  /// Automatically sends a "Hello" message from the user, then opens Chat
  /// Details with that exact conversation so the message shows immediately.
  Future<void> _sayHello() async {
    if (_openingChat || profile.id.isEmpty) return;
    AnalyticsService.instance.buttonTap('say_hello');
    FacebookEvents.instance.sayHelloClicked(profile.id);
    setState(() => _openingChat = true);
    String? conversationId;
    try {
      try {
        final sent = await context.read<ChatRepository>().sendUserMessage(
          partnerId: profile.id,
          message: 'Hello',
        );
        if (sent.conversationId.isNotEmpty) {
          conversationId = sent.conversationId;
        }
      } catch (e, stack) {
        ChatLog.failure('say hello message failed', e, stack);
      }
      if (!mounted) return;
      await openPartnerChat(
        context,
        partnerId: profile.id,
        name: profile.name,
        avatar: profile.imageUrl ?? '',
        conversationId: conversationId,
      );
    } finally {
      if (mounted) {
        setState(() => _openingChat = false);
      } else {
        _openingChat = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.surface,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: AppDimensions.md),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.pagePadding,
            AppDimensions.sm,
            AppDimensions.pagePadding,
            0,
          ),
          child: Row(
            children: [
              Expanded(
                child: _SayHelloButton(
                  key: const ValueKey('details-say-hello'),
                  isSending: _openingChat,
                  onPressed: _sayHello,
                ),
              ),
              const SizedBox(width: AppDimensions.sm),
              _GiftActionButton(
                key: const ValueKey('details-gift'),
                onPressed: profile.id.isEmpty
                    ? null
                    : () => showSendGiftSheet(
                        context,
                        partnerId: profile.id,
                        partnerName: profile.name,
                      ),
              ),
              const SizedBox(width: AppDimensions.sm),
              Expanded(
                child: PrimaryButton(
                  label: AppStrings.callMe,
                  icon: Icons.videocam_rounded,
                  onPressed: _call,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SayHelloButton extends StatelessWidget {
  const _SayHelloButton({
    super.key,
    required this.onPressed,
    required this.isSending,
  });

  final VoidCallback? onPressed;
  final bool isSending;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppDimensions.radiusPill);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [AppColors.sayHelloBg, AppColors.pinkTint],
        ),
        borderRadius: radius,
        border: Border.all(
          color: AppColors.purpleBright.withValues(alpha: 0.28),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.purpleBright.withValues(alpha: 0.18),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: isSending ? null : onPressed,
          child: SizedBox(
            height: AppDimensions.buttonHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.sm),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (isSending)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.purpleMid,
                      ),
                    )
                  else
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [AppColors.purpleBright, AppColors.pinkDeep],
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.purpleBright.withValues(
                              alpha: 0.28,
                            ),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.waving_hand_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      AppStrings.sayHello,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.button.copyWith(
                        color: AppColors.purpleDeep,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        letterSpacing: 0.1,
                      ),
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

class _GiftActionButton extends StatelessWidget {
  const _GiftActionButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: AppDimensions.buttonHeight,
      decoration: BoxDecoration(
        color: AppColors.pinkTint,
        borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
        border: Border.all(color: AppColors.pink.withValues(alpha: 0.5)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.card_giftcard_rounded,
                  size: 20,
                  color: AppColors.pinkDeep,
                ),
                const SizedBox(width: 6),
                Text(
                  AppStrings.giftButtonLabel,
                  style: AppTypography.button.copyWith(
                    color: AppColors.pinkDeep,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
