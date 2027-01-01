import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/avatar_image.dart';
import '../../../core/widgets/blocked_badge.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/screen_header.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../data/models/chat_preview.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../discover/bloc/discover_bloc.dart';
import '../bloc/chats_bloc.dart';

class ChatsScreen extends StatelessWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SoftBackdrop(
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ScreenHeader(
              title: AppStrings.messagesTitle,
              subtitle: AppStrings.messagesSubtitle,
            ),
            Expanded(
              child: BlocConsumer<ChatsBloc, ChatsState>(
                // A refresh error while chats are on screen: tell the user.
                listenWhen: (a, b) =>
                    a.errorMessage != b.errorMessage &&
                    b.errorMessage != null &&
                    b.status == ChatsStatus.success,
                listener: (context, state) => ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(state.errorMessage!),
                      behavior: SnackBarBehavior.floating,
                    ),
                  ),
                builder: (context, state) {
                  if (state.isLoading) return const _ChatsShimmer();
                  if (state.status == ChatsStatus.failure) {
                    return _ErrorView(
                      message:
                          state.errorMessage ?? AppStrings.somethingWentWrong,
                      onRetry: () =>
                          context.read<ChatsBloc>().add(const ChatsLoaded()),
                    );
                  }
                  return RefreshIndicator(
                    color: AppColors.pinkDeep,
                    onRefresh: () {
                      final bloc = context.read<ChatsBloc>();
                      bloc.add(const ChatsRefreshed(fromFirstPage: true));
                      return bloc.stream
                          .firstWhere((s) => !s.isRefreshing && !s.isLoading)
                          .timeout(
                            const Duration(seconds: 30),
                            onTimeout: () => bloc.state,
                          );
                    },
                    child: state.chats.isEmpty
                        ? const _EmptyView()
                        : NotificationListener<Notification>(
                            onNotification: (n) {
                              _maybeLoadNextPage(context, n);
                              return false;
                            },
                            child: ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: EdgeInsets.fromLTRB(
                                AppDimensions.md,
                                AppDimensions.xs,
                                AppDimensions.md,
                                // Room for the floating bottom bar.
                                MediaQuery.paddingOf(context).bottom +
                                    AppDimensions.md,
                              ),
                              children: [
                                for (final (i, chat) in state.chats.indexed)
                                  FadeSlideIn(
                                    key: ValueKey('chat-${chat.id}'),
                                    // Stagger within each page, so appended
                                    // pages animate in without a long wait.
                                    delay: Duration(
                                      milliseconds:
                                          (i % ChatsBloc.pageSize) * 70,
                                    ),
                                    child: GestureDetector(
                                      key: ValueKey('chat-tile-${chat.id}'),
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => _openChat(context, chat),
                                      child: _ChatTile(chat: chat),
                                    ),
                                  ),
                                if (state.isLoadingMore)
                                  const Padding(
                                    key: ValueKey('chats-loading-more'),
                                    padding: EdgeInsets.symmetric(
                                      vertical: AppDimensions.md,
                                    ),
                                    child: Center(
                                      child: SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          color: AppColors.pinkDeep,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for the next page when the list is scrolled near its end, or when
/// the first page is too short to scroll at all. The bloc ignores the
/// request while one is running or when no more pages exist.
void _maybeLoadNextPage(BuildContext context, Notification n) {
  final ScrollMetrics metrics;
  // Overscroll: pulling up at the very bottom (Android) still asks.
  if (n is ScrollUpdateNotification ||
      n is ScrollEndNotification ||
      n is OverscrollNotification) {
    metrics = (n as ScrollNotification).metrics;
  } else if (n is ScrollMetricsNotification) {
    metrics = n.metrics;
  } else {
    return;
  }
  if (metrics.axis != Axis.vertical || metrics.extentAfter > 200) return;
  final state = context.read<ChatsBloc>().state;
  if (!state.hasMore || state.isLoadingMore || state.isRefreshing) return;
  // After a failed page, wait for the user to scroll again rather than
  // retrying on every layout change.
  if (n is ScrollMetricsNotification && state.errorMessage != null) return;
  context.read<ChatsBloc>().add(const ChatsNextPageRequested());
}

/// Opens the chat; the list reloads on return (unread counts, new
/// messages).
Future<void> _openChat(BuildContext context, ChatPreview chat) async {
  final bloc = context.read<ChatsBloc>();
  final cachedAvatar = _ChatTileState._avatarCache[chat.partnerId];
  final target = (cachedAvatar != null && cachedAvatar.isNotEmpty)
      ? chat.copyWith(avatar: cachedAvatar)
      : chat;
  await Navigator.of(
    context,
  ).pushNamed(AppRoutes.chatDetails, arguments: target);
  if (!bloc.isClosed) bloc.add(const ChatsRefreshed());
}

/// Skeleton rows while the chat list loads.
class _ChatsShimmer extends StatelessWidget {
  const _ChatsShimmer();

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: ListView.builder(
        key: const ValueKey('chats-loading'),
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.xl),
        itemCount: 6,
        itemBuilder: (_, _) => const Padding(
          padding: EdgeInsets.symmetric(vertical: AppDimensions.md),
          child: Row(
            children: [
              ShimmerBox(
                width: AppDimensions.avatarSize,
                height: AppDimensions.avatarSize,
                radius: AppDimensions.avatarSize / 2,
              ),
              SizedBox(width: AppDimensions.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShimmerBox(width: 120, height: 14),
                    SizedBox(height: 8),
                    ShimmerBox(width: double.infinity, height: 12),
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

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    // A scrollable so pull-to-refresh works on the empty state.
    return ListView(
      key: const ValueKey('chats-empty'),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.5,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 56,
                  color: AppColors.pinkSoft,
                ),
                const SizedBox(height: AppDimensions.md),
                Text(AppStrings.noChats, style: AppTypography.sectionTitle),
                const SizedBox(height: 4),
                Text(
                  AppStrings.noChatsHint,
                  style: AppTypography.screenSubtitle,
                ),
              ],
            ),
          ),
        ),
      ],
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
      key: const ValueKey('chats-error'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.xxxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 56,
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

class _ChatTile extends StatefulWidget {
  const _ChatTile({required this.chat});

  final ChatPreview chat;

  @override
  State<_ChatTile> createState() => _ChatTileState();
}

class _ChatTileState extends State<_ChatTile> {
  static final Map<String, String> _avatarCache = {};
  static final Map<String, Future<String?>> _inFlight = {};

  String? _resolvedAvatar;

  @override
  void initState() {
    super.initState();
    _resolvePartnerAvatar();
  }

  @override
  void didUpdateWidget(covariant _ChatTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chat.partnerId != widget.chat.partnerId) {
      _resolvedAvatar = null;
      _resolvePartnerAvatar();
    }
  }

  String? _fromDiscoverBloc(BuildContext context) {
    final partnerId = widget.chat.partnerId;
    if (partnerId.isEmpty) return null;
    try {
      final profiles = context.watch<DiscoverBloc>().state.profiles;
      for (final p in profiles) {
        if (p.id == partnerId) {
          final url = p.avatarImageUrl;
          if (url != null && url.isNotEmpty) {
            _avatarCache[partnerId] = url;
            return url;
          }
          break;
        }
      }
    } catch (_) {}
    return null;
  }

  void _resolvePartnerAvatar() {
    final partnerId = widget.chat.partnerId;
    if (partnerId.isEmpty) return;
    final cached = _avatarCache[partnerId];
    if (cached != null && cached.isNotEmpty) {
      _resolvedAvatar = cached;
      return;
    }
    try {
      final discover = context.read<DiscoverRepository>();
      final future = _inFlight.putIfAbsent(partnerId, () async {
        try {
          final res = await discover.getPartnerDetails(partnerId);
          final p = res.profile;
          final url = p.avatarImageUrl;
          if (url != null && url.isNotEmpty) {
            _avatarCache[partnerId] = url;
            return url;
          }
        } catch (_) {}
        return null;
      });
      unawaited(
        future.then((url) {
          _inFlight.remove(partnerId);
          if (!mounted || url == null || url.isEmpty) return;
          if (_resolvedAvatar != url) {
            setState(() => _resolvedAvatar = url);
          }
        }),
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final chat = widget.chat;
    final discoverAvatar = _fromDiscoverBloc(context);
    final displayAvatar =
        discoverAvatar ?? _resolvedAvatar ?? _avatarCache[chat.partnerId] ?? chat.avatar;
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: 11,
      ),
      decoration: Glass.card(radius: 24),
      child: Row(
        children: [
          // A pink ring marks unread chats.
          Container(
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.sayHelloBg,
              gradient: chat.unread > 0 ? AppColors.buttonGradient : null,
            ),
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: AvatarImage(
                asset: displayAvatar,
                size: AppDimensions.avatarSize - 4,
                radius: AppDimensions.avatarSize / 2,
              ),
            ),
          ),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        chat.name.trim().isEmpty ? 'Unknown' : chat.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyBold.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (chat.isBlocked) ...[
                      const SizedBox(width: 6),
                      const BlockedBadge(compact: true),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  chat.message,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption.copyWith(
                    fontSize: 13.5,
                    color: chat.unread > 0 ? AppColors.heading : null,
                    fontWeight: chat.unread > 0 ? FontWeight.w700 : null,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppDimensions.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                chat.time,
                style: AppTypography.captionSmall.copyWith(
                  color: chat.unread > 0 ? const Color(0xFFB80F61) : null,
                ),
              ),
              if (chat.unread > 0) ...[
                const SizedBox(height: 6),
                Container(
                  constraints: const BoxConstraints(
                    minWidth: 22,
                    minHeight: 22,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD3126F),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Text(
                    '${chat.unread}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
