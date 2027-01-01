import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/media/image_picker_service.dart';
import '../../../core/notifications/onesignal_push_service.dart';
import '../../../core/widgets/avatar_image.dart';
import '../../../core/widgets/coin_chip.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/soft_button.dart';
import '../../../core/router/app_router.dart';
import '../../../data/models/chat_message.dart';
import '../../../data/models/chat_preview.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/repositories/diamond_repository.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/safety_repository.dart';
import '../../gift/view/send_gift_sheet.dart';
import '../../partner_safety/view/partner_safety_sheet.dart';
import '../../partner_safety/view/unblock_partner_dialog.dart';
import '../../video_call/view/call_limit_dialog.dart';
import '../../../core/payments/google_play_payments.dart';
import '../../../core/payments/payment_checkout.dart';
import '../../wallet/bloc/diamond_bloc.dart';
import '../bloc/chat_details_bloc.dart';

/// One conversation: messages from the API (paged, older ones load while
/// scrolling up), the video-call rate and the message field. New messages
/// arrive live over the chat socket.
class ChatDetailsScreen extends StatelessWidget {
  const ChatDetailsScreen({super.key, required this.chat});

  final ChatPreview chat;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (ctx) {
            DiscoverRepository? discover;
            SafetyRepository? safety;
            try {
              discover = ctx.read<DiscoverRepository>();
            } catch (_) {}
            try {
              safety = ctx.read<SafetyRepository>();
            } catch (_) {}
            final initialBlocked =
                chat.isBlocked ||
                (safety?.isPartnerBlocked(chat.partnerId) ?? false);
            return ChatDetailsBloc(
              repository: ctx.read<ChatRepository>(),
              discoverRepository: discover,
              safetyRepository: safety,
              conversationId: chat.id,
              partnerId: chat.partnerId,
              initialIsBlocked: initialBlocked,
            )..add(const ChatDetailsLoaded());
          },
        ),
        // The header's diamond balance (this screen is opened above Home, so
        // it seeds from DiamondRepository and silently refreshes from API).
        BlocProvider(
          create: (ctx) {
            final repo = ctx.read<DiamondRepository>();
            return DiamondBloc(
              repository: repo,
              checkout: ctx.read<PaymentCheckout>(),
              play: ctx.read<PlayPayments?>(),
            )..add(DiamondBalanceRequested(silent: repo.latestBalance != null));
          },
        ),
      ],
      child: _ChatDetailsView(chat: chat),
    );
  }
}

class _ChatDetailsView extends StatefulWidget {
  const _ChatDetailsView({required this.chat});

  final ChatPreview chat;

  @override
  State<_ChatDetailsView> createState() => _ChatDetailsViewState();
}

class _ChatDetailsViewState extends State<_ChatDetailsView> {
  String? _resolvedAvatar;

  @override
  void initState() {
    super.initState();
    OneSignalPushService.instance.setActiveConversation(widget.chat.id);
    _resolveHeaderAvatar();
  }

  @override
  void didUpdateWidget(covariant _ChatDetailsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chat.id != widget.chat.id) {
      OneSignalPushService.instance.clearActiveConversation(oldWidget.chat.id);
      OneSignalPushService.instance.setActiveConversation(widget.chat.id);
    }
    if (oldWidget.chat.partnerId != widget.chat.partnerId) {
      _resolvedAvatar = null;
      _resolveHeaderAvatar();
    }
  }

  void _resolveHeaderAvatar() {
    final partnerId = widget.chat.partnerId;
    if (partnerId.isEmpty) return;
    try {
      final discover = context.read<DiscoverRepository>();
      unawaited(
        discover.getPartnerDetails(partnerId).then((res) {
          if (!mounted) return;
          final p = res.profile;
          final next = p.isReal
              ? (p.avatarUrl.trim().isEmpty ? null : p.avatarImageUrl)
              : p.avatarImageUrl;
          if (next != null && next.isNotEmpty && next != _resolvedAvatar) {
            setState(() => _resolvedAvatar = next);
          }
        }).catchError((Object _) {}),
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    OneSignalPushService.instance.clearActiveConversation(widget.chat.id);
    super.dispose();
  }

  void _comingSoon(BuildContext context, String action) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(AppStrings.comingSoon(action, widget.chat.name)),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final chat = widget.chat;
    final isBlocked = context.select<ChatDetailsBloc, bool>(
      (b) => b.state.isBlocked,
    );
    return Scaffold(
      body: SoftBackdrop(
        child: Column(
          children: [
            _Header(
              chat: chat,
              avatarOverride: _resolvedAvatar,
              isBlocked: isBlocked,
            ),
            Expanded(
              child: Stack(
                children: [
                  const Positioned.fill(child: _MessagesBody()),
                  if (!isBlocked)
                    Positioned(
                      right: AppDimensions.lg,
                      bottom: AppDimensions.lg,
                      child: _CallRatePill(
                        onTap: () =>
                            _comingSoon(context, AppStrings.callingAction),
                      ),
                    ),
                ],
              ),
            ),
            if (isBlocked)
              _BlockedComposerBar(chat: chat)
            else
              _Composer(chat: chat),
          ],
        ),
      ),
    );
  }
}

/// Floating light bar: back, avatar with online dot, name, balance and menu.
class _Header extends StatelessWidget {
  const _Header({
    required this.chat,
    this.avatarOverride,
    this.isBlocked = false,
  });

  final ChatPreview chat;
  final String? avatarOverride;
  final bool isBlocked;

  void _openPartnerProfile(BuildContext context) {
    Navigator.of(context).pushNamed<ProfileModel>(
      AppRoutes.profileDetails,
      arguments: ProfileModel(
        id: chat.partnerId,
        name: chat.name,
        avatarUrl: chat.avatar,
        isBlocked: isBlocked,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: SafeArea(
        bottom: false,
        child: Container(
          height: 68,
          margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: Glass.card(),
          child: Center(
            child: Row(
              children: [
                _RoundButton(
                  key: const ValueKey('chat-back'),
                  icon: Icons.arrow_back_rounded,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: AppDimensions.sm),
                Expanded(
                  child: GestureDetector(
                    key: const ValueKey('chat-partner-profile'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _openPartnerProfile(context),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(1.5),
                          decoration: const BoxDecoration(
                            gradient: AppColors.buttonGradient,
                            shape: BoxShape.circle,
                          ),
                          child: AvatarImage(
                            asset: avatarOverride ?? chat.avatar,
                            size: 39,
                            radius: 20,
                          ),
                        ),
                        const SizedBox(width: AppDimensions.sm),
                        Expanded(
                          child: Text(
                            chat.name.trim().isEmpty ? 'Unknown' : chat.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.sectionTitle.copyWith(
                              color: AppColors.heading,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppDimensions.sm),
                // The diamond balance (the same number as Discover's chip).
                // A big number makes it smaller, not her name shorter.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.33,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: BlocBuilder<DiamondBloc, DiamondState>(
                      buildWhen: (a, b) => a.balance != b.balance,
                      builder: (context, state) => CoinChip(
                        key: const ValueKey('chat-diamonds'),
                        coins: state.balance,
                        compact: MediaQuery.sizeOf(context).width < 380,
                        onTap: () async {
                          final diamonds = context.read<DiamondBloc>();
                          final purchasedBalance =
                              await showDiamondPurchaseDialog(context);
                          if (diamonds.isClosed) return;
                          if (purchasedBalance != null) {
                            diamonds.add(
                              DiamondBalanceUpdated(purchasedBalance),
                            );
                          }
                          diamonds.add(
                            const DiamondBalanceRequested(silent: true),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppDimensions.sm),
                // Same Report / Block sheet as Profile Details, for this
                // conversation's partner.
                _RoundButton(
                  key: const ValueKey('chat-more'),
                  icon: Icons.more_vert_rounded,
                  onTap: () => showPartnerSafetySheet(
                    context,
                    partnerId: chat.partnerId,
                    partnerName: chat.name,
                    isBlocked: isBlocked,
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

class _RoundButton extends StatelessWidget {
  const _RoundButton({super.key, required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: const BoxDecoration(
          color: Color(0xFFF3E8FB),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 21, color: AppColors.heading),
      ),
    );
  }
}

/// Loading / error / empty / message list.
class _MessagesBody extends StatelessWidget {
  const _MessagesBody();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ChatDetailsBloc, ChatDetailsState>(
      builder: (context, state) {
        if (state.isLoading) {
          return const Center(
            key: ValueKey('chat-messages-loading'),
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.purpleBright,
              ),
            ),
          );
        }
        if (state.status == ChatDetailsStatus.failure) {
          return _ErrorView(
            message: state.errorMessage ?? AppStrings.somethingWentWrong,
            onRetry: () =>
                context.read<ChatDetailsBloc>().add(const ChatDetailsLoaded()),
          );
        }
        if (state.messages.isEmpty) return const _EmptyView();
        return _MessageList(state: state);
      },
    );
  }
}

/// Newest at the bottom; scrolling up loads older pages.
class _MessageList extends StatefulWidget {
  const _MessageList({required this.state});

  final ChatDetailsState state;

  @override
  State<_MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<_MessageList> {
  final _controller = ScrollController();

  /// Older messages start loading this close to the top (logical px).
  static const double _loadOlderExtent = 300;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_maybeLoadOlder);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadOlder());
  }

  @override
  void didUpdateWidget(covariant _MessageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A short page may not fill the screen (nothing to scroll): keep
    // loading until it does or there is nothing older.
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadOlder());
  }

  void _maybeLoadOlder() {
    if (!mounted || !_controller.hasClients) return;
    final s = widget.state;
    if (!s.hasMore || s.isLoadingMore || s.loadMoreFailed) return;
    final position = _controller.position;
    // The list is reversed: the top (oldest) is the max scroll extent.
    if (position.maxScrollExtent - position.pixels <= _loadOlderExtent) {
      context.read<ChatDetailsBloc>().add(const ChatDetailsOlderRequested());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    // Chronological entries (time labels between groups), then newest
    // first for the reversed list.
    final entries = <Object>[];
    DateTime? previous;
    for (final m in s.messages) {
      final at = m.createdAt;
      if (at != null &&
          (previous == null ||
              !_sameDay(previous, at) ||
              at.difference(previous).inMinutes >= 15)) {
        entries.add(at);
      }
      if (at != null) previous = at;
      entries.add(m);
    }
    final reversed = entries.reversed.toList();
    final showTop = s.hasMore || s.isLoadingMore || s.loadMoreFailed;

    // A short chat sits at the top (as in the design); a long one scrolls
    // with the newest message at the bottom.
    return Align(
      alignment: Alignment.topCenter,
      child: ListView.builder(
        key: const ValueKey('chat-messages'),
        controller: _controller,
        reverse: true,
        shrinkWrap: true,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.lg,
          AppDimensions.md,
          AppDimensions.lg,
          // Room so the last message is not hidden under the rate pill.
          72,
        ),
        itemCount: reversed.length + (showTop ? 1 : 0),
        itemBuilder: (context, i) {
          if (i == reversed.length) {
            return _OlderLoader(
              failed: s.loadMoreFailed,
              onRetry: () => context.read<ChatDetailsBloc>().add(
                const ChatDetailsOlderRequested(),
              ),
              retryBlocked: s.isLoadingMore,
            );
          }
          final entry = reversed[i];
          if (entry is DateTime) return _TimeLabel(time: entry);
          final m = entry as ChatMessage;
          return Padding(
            key: ValueKey('msg-${m.id}'),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Align(
              alignment: m.fromMe
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: m.type == ChatMessageType.call
                  ? _CallChip(message: m)
                  : m.type == ChatMessageType.image
                  ? _ImageBubble(message: m)
                  : _TextBubble(message: m),
            ),
          );
        },
      ),
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

/// Spinner (or "tap to retry") above the oldest loaded message.
class _OlderLoader extends StatelessWidget {
  const _OlderLoader({
    required this.failed,
    required this.onRetry,
    required this.retryBlocked,
  });

  final bool failed;
  final VoidCallback onRetry;
  final bool retryBlocked;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: const ValueKey('chat-older-loader'),
      padding: const EdgeInsets.symmetric(vertical: AppDimensions.md),
      child: Center(
        child: failed
            ? TextButton(
                onPressed: retryBlocked ? null : onRetry,
                child: Text(
                  AppStrings.loadMoreFailed,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.pinkDeep,
                  ),
                ),
              )
            : const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.purpleBright,
                ),
              ),
      ),
    );
  }
}

/// Centered time between message groups, e.g. "9:44 AM".
class _TimeLabel extends StatelessWidget {
  const _TimeLabel({required this.time});

  final DateTime time;

  static const _months = [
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

  static String format(DateTime time, DateTime now) {
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final clock =
        '$hour:${time.minute.toString().padLeft(2, '0')} '
        '${time.hour < 12 ? 'AM' : 'PM'}';
    final today = DateTime(now.year, now.month, now.day);
    final days = today
        .difference(DateTime(time.year, time.month, time.day))
        .inDays;
    if (days == 0) return clock;
    if (days == 1) return 'Yesterday, $clock';
    final date = '${time.day} ${_months[time.month - 1]}';
    return time.year == now.year
        ? '$date, $clock'
        : '$date ${time.year}, $clock';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppDimensions.sm),
      child: Center(
        child: Text(
          format(time, DateTime.now()),
          style: AppTypography.captionSmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Call record: red "Rejected" / "Missed", or lilac "Video call · 0:42".
class _CallChip extends StatelessWidget {
  const _CallChip({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final answered = message.isAnsweredCall;
    final String label;
    final IconData icon;
    if (answered) {
      final s = message.callSeconds ?? 0;
      label =
          '${AppStrings.callVideo} · '
          '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
      icon = Icons.videocam_rounded;
    } else {
      label = message.callStatus == 'missed'
          ? AppStrings.callMissed
          : AppStrings.callRejected;
      icon = Icons.phone_missed_rounded;
    }
    final color = answered ? AppColors.sayHelloText : const Color(0xFFB3123B);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      decoration: BoxDecoration(
        color: answered ? AppColors.sayHelloBg : const Color(0xFFFFE9EE),
        borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 7),
          Text(
            label,
            style: AppTypography.captionSmall.copyWith(
              color: color,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _TextBubble extends StatelessWidget {
  const _TextBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final mine = message.fromMe;
    const r = Radius.circular(21);
    const tail = Radius.circular(6);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.72,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
        decoration: BoxDecoration(
          gradient: mine ? AppColors.bubbleGradient : null,
          color: mine ? null : AppColors.surface,
          boxShadow: [
            BoxShadow(
              color: (mine ? AppColors.pinkDeep : AppColors.navy).withValues(
                alpha: mine ? 0.2 : 0.07,
              ),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
          borderRadius: BorderRadius.only(
            topLeft: r,
            topRight: r,
            bottomLeft: mine ? r : tail,
            bottomRight: mine ? tail : r,
          ),
        ),
        child: Text(
          message.text,
          style: AppTypography.body.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            height: 1.35,
            color: mine ? Colors.white : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// A sent / received photo message; tap to view it full screen.
class _ImageBubble extends StatelessWidget {
  const _ImageBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final mine = message.fromMe;
    const r = Radius.circular(21);
    const tail = Radius.circular(6);
    final radius = BorderRadius.only(
      topLeft: r,
      topRight: r,
      bottomLeft: mine ? r : tail,
      bottomRight: mine ? tail : r,
    );
    return GestureDetector(
      key: ValueKey('chat-image-${message.id}'),
      onTap: () => _openFullImage(context, message.imageUrl),
      child: ClipRRect(
        borderRadius: radius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220, maxHeight: 280),
          child: AspectRatio(
            aspectRatio: 1,
            child: NetworkImageFallback(
              url: message.imageUrl,
              fit: BoxFit.cover,
              fallback: const _ChatImageUnavailable(),
            ),
          ),
        ),
      ),
    );
  }

  static void _openFullImage(BuildContext context, String? url) {
    if (url == null || url.isEmpty) return;
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black,
        pageBuilder: (_, _, _) => _FullImageView(url: url),
      ),
    );
  }
}

/// Shown in place of the photo when it has no URL or fails to load.
class _ChatImageUnavailable extends StatelessWidget {
  const _ChatImageUnavailable({this.onDark = false});

  /// Over the full-screen black viewer instead of the bubble's pink tint.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      key: const ValueKey('chat-image-unavailable'),
      color: onDark ? Colors.transparent : AppColors.pinkTint,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.broken_image_rounded,
              size: 32,
              color: onDark
                  ? Colors.white.withValues(alpha: 0.6)
                  : AppColors.purpleBright.withValues(alpha: 0.45),
            ),
            const SizedBox(height: 4),
            Text(
              AppStrings.chatImageUnavailable,
              style: AppTypography.captionSmall.copyWith(
                color: onDark ? Colors.white : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen, pinch-to-zoom view of a chat photo; tap or × closes it.
class _FullImageView extends StatelessWidget {
  const _FullImageView({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).maybePop(),
      child: SafeArea(
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: NetworkImageFallback(
                  url: url,
                  fit: BoxFit.contain,
                  fallback: const _ChatImageUnavailable(onDark: true),
                ),
              ),
            ),
            Positioned(
              top: AppDimensions.sm,
              right: AppDimensions.sm,
              child: IconButton(
                key: const ValueKey('chat-image-view-close'),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Floating "💎 2,100 / Min" video-call rate.
class _CallRatePill extends StatelessWidget {
  const _CallRatePill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      key: const ValueKey('chat-call-rate'),
      onTap: onTap,
      child: Container(),
    );
  }
}

/// Shown instead of the composer when **this user** has blocked the partner.
class _BlockedComposerBar extends StatelessWidget {
  const _BlockedComposerBar({required this.chat});

  final ChatPreview chat;

  @override
  Widget build(BuildContext context) {
    final name = chat.name.trim().isEmpty ? AppStrings.deletedPartnerName : chat.name;
    return SafeArea(
      top: false,
      child: Container(
        key: const ValueKey('chat-blocked-banner'),
        margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.lg,
          vertical: AppDimensions.md,
        ),
        decoration: Glass.card(radius: AppDimensions.radiusXl),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Color(0xFFFFE9EE),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.block_rounded,
                size: 20,
                color: Color(0xFFB3123B),
              ),
            ),
            const SizedBox(width: AppDimensions.md),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.youBlockedPartner,
                    style: AppTypography.bodyBold.copyWith(
                      fontSize: 14,
                      color: AppColors.heading,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    AppStrings.blockedPartnerCannotContact,
                    style: AppTypography.captionSmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppDimensions.sm),
            SizedBox(
              width: 96,
              height: 38,
              child: SoftButton(
                key: const ValueKey('chat-unblock-button'),
                label: AppStrings.unblockAction,
                onPressed: chat.partnerId.isEmpty
                    ? null
                    : () => showUnblockPartnerDialog(
                        context,
                        partnerId: chat.partnerId,
                        partnerName: name,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom panel: message field and Send button (`message:send` over the
/// chat socket). The field clears once the message is saved; a failed send
/// keeps the text and shows why.
class _Composer extends StatefulWidget {
  const _Composer({required this.chat});

  final ChatPreview chat;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _controller = TextEditingController();

  /// Text that was sent and is waiting for its ack.
  String? _pending;

  /// The picked photo: it stays in the bar, with an optional message, until
  /// Send is tapped.
  String? _photo;

  /// What to send once the running send is done: a photo and its message are
  /// two messages for the server.
  VoidCallback? _next;

  void _send() {
    final bloc = context.read<ChatDetailsBloc>();
    if (bloc.state.isSending || bloc.state.isSendingImage) return;
    final text = _controller.text.trim();
    final photo = _photo;
    void sendText() {
      _pending = text;
      bloc.add(ChatDetailsMessageSent(text));
    }

    void sendPhoto() => bloc.add(ChatDetailsImageSent(photo!));

    if (photo == null) {
      if (text.isNotEmpty) sendText();
    } else if (text.isEmpty) {
      sendPhoto();
    } else if (bloc.conversationId.isEmpty) {
      // Only a text can start a conversation: it goes first.
      _next = sendPhoto;
      sendText();
    } else {
      _next = sendText;
      sendPhoto();
    }
  }

  void _removePhoto() => setState(() => _photo = null);

  Future<void> _attachImage() async {
    final bloc = context.read<ChatDetailsBloc>();
    if (bloc.state.isSending || bloc.state.isSendingImage) return;
    final path = await context.read<ImagePickerService>().pickFromGallery();
    if (!mounted || path == null) return;
    setState(() => _photo = path);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ChatDetailsBloc, ChatDetailsState>(
      listenWhen: (a, b) =>
          (a.isSending && !b.isSending) ||
          (a.isSendingImage && !b.isSendingImage) ||
          (b.sendError != null && a.sendError != b.sendError),
      listener: (context, state) {
        final sent = _pending;
        final next = _next;
        _pending = null;
        _next = null;
        if (state.sendError == null) {
          if (sent == null) {
            _removePhoto();
          } else if (_controller.text.trim() == sent) {
            // Saved: clear the field (unless the user typed something new).
            _controller.clear();
          }
          next?.call();
          return;
        }
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              key: const ValueKey('chat-send-error'),
              content: Text(state.sendError!),
              behavior: SnackBarBehavior.floating,
            ),
          );
      },
      buildWhen: (a, b) =>
          a.isSending != b.isSending || a.isSendingImage != b.isSendingImage,
      builder: (context, state) {
        final busy = state.isSending || state.isSendingImage;
        return SafeArea(
          top: false,
          child: Container(
            margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            padding: const EdgeInsets.all(9),
            decoration: Glass.card(radius: AppDimensions.radiusXl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.bottomLeft,
                  child: _photo == null
                      ? const SizedBox(width: double.infinity)
                      : _PhotoPreview(
                          path: _photo!,
                          onRemove: busy ? null : _removePhoto,
                        ),
                ),
                _bar(state, busy),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _bar(ChatDetailsState state, bool busy) {
    return Row(
      children: [
        PressableScale(
          key: const ValueKey('chat-attach-image'),
          onTap: busy ? null : _attachImage,
          child: Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(
              color: Color(0xFFF3E8FB),
              shape: BoxShape.circle,
            ),
            child: state.isSendingImage
                ? const Padding(
                    padding: EdgeInsets.all(13),
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.purpleBright,
                    ),
                  )
                : Icon(
                    Icons.image_rounded,
                    key: const ValueKey('chat-attach-image-icon'),
                    size: 22,
                    color: AppColors.sayHelloText,
                    semanticLabel: AppStrings.attachImage,
                  ),
          ),
        ),
        const SizedBox(width: AppDimensions.sm),
        PressableScale(
          key: const ValueKey('chat-gift'),
          onTap: widget.chat.partnerId.isEmpty
              ? null
              : () => showSendGiftSheet(
                  context,
                  partnerId: widget.chat.partnerId,
                  partnerName: widget.chat.name,
                ),
          child: Tooltip(
            message: AppStrings.giftButtonLabel,
            child: Container(
              width: 46,
              height: 46,
              decoration: const BoxDecoration(
                gradient: AppColors.goldGradient,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.card_giftcard_rounded,
                size: 22,
                color: AppColors.onGold,
                semanticLabel: AppStrings.giftButtonLabel,
              ),
            ),
          ),
        ),
        const SizedBox(width: AppDimensions.sm),
        Expanded(
          child: TextField(
            key: const ValueKey('chat-input'),
            controller: _controller,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            style: AppTypography.body.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              hintText: _photo == null
                  ? AppStrings.chatInputHint
                  : AppStrings.chatPhotoMessageHint,
              hintMaxLines: 1,
              hintStyle: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
              ),
              filled: true,
              fillColor: AppColors.background,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(23),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(23),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(23),
                borderSide: const BorderSide(color: AppColors.purpleBright),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppDimensions.sm),
        PressableScale(
          key: const ValueKey('chat-send'),
          onTap: busy ? null : _send,
          child: Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(
              gradient: AppColors.buttonGradient,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x59F0268A),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: state.isSending
                ? const Padding(
                    padding: EdgeInsets.all(13),
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.send_rounded, size: 20, color: Colors.white),
          ),
        ),
      ],
    );
  }
}

/// The photo about to be sent, with a button that takes it out again.
class _PhotoPreview extends StatelessWidget {
  const _PhotoPreview({required this.path, required this.onRemove});

  final String path;
  final VoidCallback? onRemove;

  static const double _size = 92;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: const ValueKey('chat-photo-preview'),
      padding: const EdgeInsets.fromLTRB(4, 4, 0, 10),
      child: SizedBox.square(
        dimension: _size + 12,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              bottom: 0,
              child: Container(
                width: _size,
                height: _size,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: AppColors.sayHelloBg,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  cacheWidth: (_size * MediaQuery.devicePixelRatioOf(context))
                      .round(),
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.image_rounded,
                    color: AppColors.sayHelloText,
                  ),
                ),
              ),
            ),
            Positioned(
              top: -4,
              right: -4,
              child: IconButton(
                key: const ValueKey('chat-photo-remove'),
                tooltip: AppStrings.removePhoto,
                onPressed: onRemove,
                icon: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 15,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    return Center(
      key: const ValueKey('chat-messages-empty'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.chat_bubble_outline_rounded,
            size: 52,
            color: AppColors.pinkSoft,
          ),
          const SizedBox(height: AppDimensions.md),
          Text(AppStrings.noMessages, style: AppTypography.sectionTitle),
          const SizedBox(height: 4),
          Text(AppStrings.noMessagesHint, style: AppTypography.screenSubtitle),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      key: const ValueKey('chat-messages-error'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.xxxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 52,
              color: AppColors.pinkSoft,
            ),
            const SizedBox(height: AppDimensions.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppDimensions.xl),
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
