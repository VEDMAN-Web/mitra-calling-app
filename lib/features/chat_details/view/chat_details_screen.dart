import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/services/media_picker.dart';
import '../../../core/widgets/avatars.dart';
import '../../../core/widgets/brand_loading_indicator.dart';
import '../../../core/widgets/image_source_sheet.dart';
import '../../../core/widgets/icon_tile.dart';
import '../../../core/widgets/outline_pill_button.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/shimmer_loading.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/tip_card.dart';
import '../../../data/models/chat_models.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../safety/view/user_safety_actions.dart';
import '../bloc/chat_details_bloc.dart';

class ChatDetailsScreen extends StatelessWidget {
  const ChatDetailsScreen({super.key, required this.chat});

  final ChatPreview chat;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) =>
          ChatDetailsBloc(repository: ctx.read<ChatRepository>(), chat: chat)
            ..add(const ChatDetailsStarted()),
      child: BlocListener<ChatDetailsBloc, ChatDetailsState>(
        listenWhen: (p, c) => p.noticeId != c.noticeId,
        listener: (context, state) => AppSnackbar.error(context, state.notice!),
        child: BlocSelector<ChatDetailsBloc, ChatDetailsState, bool>(
          selector: (s) => s.isSendingImage,
          builder: (context, uploadingImage) => PopScope(
            canPop: !uploadingImage,
            child: Scaffold(
              body: LightBackground(
                child: SafeArea(
                  child: ContentWidth(
                    child: Column(
                      children: [
                        _ChatHeader(chat: chat, isBusy: uploadingImage),
                        const Divider(height: 1, color: AppColors.divider),
                        Expanded(
                          child: BlocBuilder<ChatDetailsBloc, ChatDetailsState>(
                            builder: (context, state) =>
                                _MessageList(state: state),
                          ),
                        ),
                        if (uploadingImage) const _ImageCheckingBanner(),
                        const _Composer(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatHeader extends StatelessWidget {
  const _ChatHeader({required this.chat, this.isBusy = false});

  final ChatPreview chat;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      height: 74,
      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
      child: Row(
        children: [
          PressableScale(
            analyticsName: 'chat_back',
            onTap: isBusy ? null : () => Navigator.of(context).maybePop(),
            child: SizedBox(
              width: 36,
              height: 44,
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 22,
                color: isBusy ? AppColors.textSecondary : AppColors.heading,
              ),
            ),
          ),
          const SizedBox(width: 4),
          LetterAvatar(name: chat.name, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  chat.name,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.heading,
                  ),
                ),
                if (chat.isOnline)
                  const Text(
                    AppStrings.online,
                    style: TextStyle(fontSize: 11, color: AppColors.success),
                  ),
              ],
            ),
          ),
          if (chat.userId.isNotEmpty)
            PopupMenuButton<String>(
              key: const Key('chat-safety-menu'),
              icon: const Icon(
                Icons.more_vert_rounded,
                color: AppColors.heading,
              ),
              onSelected: (value) async {
                if (value == 'report') {
                  await showReportUserSheet(
                    context,
                    userId: chat.userId,
                    name: chat.name,
                  );
                } else {
                  final blocked = await blockUserFlow(
                    context,
                    userId: chat.userId,
                    name: chat.name,
                  );
                  if (blocked && context.mounted) {
                    Navigator.of(context).maybePop();
                  }
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'report',
                  child: Text(AppStrings.reportUser),
                ),
                PopupMenuItem(
                  value: 'block',
                  child: Text(AppStrings.blockUser),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _MessageList extends StatefulWidget {
  const _MessageList({required this.state});

  final ChatDetailsState state;

  @override
  State<_MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<_MessageList> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(_MessageList old) {
    super.didUpdateWidget(old);
    final before = old.state.messages.items;
    final after = widget.state.messages.items;
    if (before.isEmpty || after.isEmpty || identical(before, after)) return;
    final newest = after.last;
    if (before.last.id == newest.id) return;
    // The list is reversed (offset 0 is the latest message), so the first
    // load and older pages need no scrolling. Follow new messages: always for
    // the partner's own, otherwise only if already reading the latest ones.
    final nearBottom = !_scroll.hasClients || _scroll.position.pixels < 240;
    if (newest.isMine || nearBottom) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scroll.hasClients) return;
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final bloc = context.read<ChatDetailsBloc>();
    if (state.isLoading && state.messages.page == 0) {
      return const _MessagesSkeleton();
    }
    if (state.error != null && state.messages.page == 0) {
      return ErrorRetryView(
        message: state.error!,
        onRetry: () => bloc.add(const ChatDetailsStarted()),
      );
    }
    final messages = state.messages.items;
    final items = <Widget>[
      Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(
            color: AppColors.incomingBubble,
            borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
          ),
          child: const Text(
            AppStrings.today,
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
        ),
      ),
      const SizedBox(height: 22),
      if (messages.isEmpty && !state.hasCallRequest)
        const EmptyStateView(message: AppStrings.noMessages, emoji: '💬'),
      for (final m in messages) ...[
        _Bubble(message: m),
        const SizedBox(height: 13),
      ],
      if (state.messages.isLoadingMore) const LoadMoreIndicator(),
      if (state.hasCallRequest) ...[
        const SizedBox(height: 18),
        _CallRequestCard(
          onLater: () => bloc.add(const ChatCallRequestDeferred()),
          onAccept: () => bloc.add(const ChatCallRequestAccepted()),
        ),
      ],
      const SizedBox(height: 13),
      const TipCard(
        prefix: AppStrings.rememberPrefix,
        text: AppStrings.rememberText,
      ),
    ];
    // Reversed so the list opens at the latest message with no scrolling;
    // the Align keeps short chats at the top like before.
    return LoadMoreListener(
      onLoadMore: () => bloc.add(const ChatDetailsMoreRequested()),
      child: Align(
        alignment: Alignment.topCenter,
        child: ListView(
          controller: _scroll,
          reverse: true,
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
          children: items.reversed.toList(),
        ),
      ),
    );
  }
}

class _MessagesSkeleton extends StatelessWidget {
  const _MessagesSkeleton();

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width * 0.5;
    return AppShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 62, 18, 16),
        children: [
          for (var i = 0; i < 6; i++)
            Align(
              alignment: i.isEven
                  ? Alignment.centerLeft
                  : Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 13),
                child: ShimmerBox(width: width, height: 56, radius: 20),
              ),
            ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final mine = message.isMine;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.66;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          minWidth: maxWidth * 0.5,
        ),
        padding: const EdgeInsets.fromLTRB(15, 13, 15, 10),
        decoration: BoxDecoration(
          color: mine ? null : AppColors.incomingBubble,
          gradient: mine ? AppColors.outgoingBubbleGradient : null,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(mine ? 20 : 4),
            bottomRight: Radius.circular(mine ? 4 : 20),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (message.isImage)
              _ImageContent(message: message)
            else
              Text(
                message.text,
                style: TextStyle(
                  fontSize: 14.5,
                  color: mine ? AppColors.white : AppColors.heading,
                ),
              ),
            const SizedBox(height: 8),
            Text(
              message.time,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 9.5,
                color: mine
                    ? Colors.white.withValues(alpha: 0.85)
                    : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The photo inside a chat bubble.
class _ImageContent extends StatelessWidget {
  const _ImageContent({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final mine = message.isMine;
    final soft = mine
        ? Colors.white.withValues(alpha: 0.85)
        : AppColors.textSecondary;
    return ClipRRect(
      key: ValueKey('image-message-${message.id}'),
      borderRadius: BorderRadius.circular(14),
      child: Image.network(
        message.imageUrl!,
        width: double.infinity,
        height: 200,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : SizedBox(
                height: 200,
                child: Center(
                  child: CircularProgressIndicator(strokeWidth: 2, color: soft),
                ),
              ),
        errorBuilder: (context, _, _) => SizedBox(
          height: 120,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.broken_image_outlined, color: soft),
                const SizedBox(height: 6),
                Text(
                  AppStrings.imageUnavailable,
                  style: TextStyle(fontSize: 11.5, color: soft),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CallRequestCard extends StatelessWidget {
  const _CallRequestCard({required this.onLater, required this.onAccept});

  final VoidCallback onLater;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.requestCardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.requestCardBorder),
      ),
      child: Column(
        children: [
          const Row(
            children: [
              IconTile(
                emoji: '🎥',
                size: 44,
                radius: 13,
                background: AppColors.requestIconBg,
              ),
              SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppStrings.videoCallRequest,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.heading,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      AppStrings.videoCallRequestDesc,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.requestSubtitle,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: OutlineAccentButton(
                  label: AppStrings.later,
                  color: AppColors.pinkDeep,
                  onPressed: onLater,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PrimaryButton(
                  label: AppStrings.accept,
                  height: 40,
                  borderRadius: AppDimensions.radiusPill,
                  gradient: AppColors.purpleButtonGradient,
                  labelStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.white,
                  ),
                  onPressed: onAccept,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ImageCheckingBanner extends StatelessWidget {
  const _ImageCheckingBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: AppColors.iconTint,
      child: const Center(child: BrandLoadingIndicator(size: 28)),
    );
  }
}

class _Composer extends StatefulWidget {
  const _Composer();

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Text of the message waiting for the server's ack.
  String? _pending;

  /// + button: pick a photo (camera or gallery) and send it.
  Future<void> _attach() async {
    final bloc = context.read<ChatDetailsBloc>();
    if (bloc.state.isSending) return;
    final picker = context.read<MediaPicker>();
    final fromCamera = await showImageSourceSheet(context);
    if (fromCamera == null || !mounted) return;
    try {
      final path = await picker.pickImage(fromCamera: fromCamera);
      if (path != null) bloc.add(ChatImageSent(path));
    } catch (_) {
      if (mounted) AppSnackbar.error(context, AppStrings.imagePickFailed);
    }
  }

  /// Sends over the socket. The draft stays until the server confirms, so
  /// nothing is lost if sending fails; taps while sending are ignored.
  void _send() {
    final bloc = context.read<ChatDetailsBloc>();
    final text = _controller.text.trim();
    if (text.isEmpty || bloc.state.isSending) return;
    _pending = text;
    bloc.add(ChatMessageSent(text));
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<ChatDetailsBloc, ChatDetailsState>(
      listenWhen: (p, c) => c.sentCount != p.sentCount,
      listener: (context, _) {
        // Clear only if the partner hasn't started typing something else.
        if (_controller.text.trim() == _pending) _controller.clear();
        _pending = null;
      },
      child: _buildComposer(),
    );
  }

  Widget _buildComposer() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 18, 14),
      child: Row(
        children: [
          BlocSelector<ChatDetailsBloc, ChatDetailsState, bool>(
            selector: (state) => state.isSendingImage,
            builder: (context, uploading) => PressableScale(
              key: const Key('attach-image'),
              analyticsName: 'chat_attach_image',
              onTap: uploading ? null : _attach,
              scale: 0.9,
              child: SizedBox(
                width: 26,
                height: 26,
                child: uploading
                    ? const Padding(
                        padding: EdgeInsets.all(3),
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: AppColors.purpleBright,
                        ),
                      )
                    : const Icon(
                        Icons.add_rounded,
                        size: 26,
                        color: AppColors.purpleBright,
                      ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.composerBg,
                borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
                border: Border.all(color: AppColors.fieldBorder),
              ),
              alignment: Alignment.centerLeft,
              child: TextField(
                controller: _controller,
                onSubmitted: (_) => _send(),
                textInputAction: TextInputAction.send,
                style: const TextStyle(fontSize: 14, color: AppColors.heading),
                decoration: const InputDecoration(
                  hintText: AppStrings.typeMessage,
                  hintStyle: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          PressableScale(
            analyticsName: 'chat_send',
            onTap: _send,
            scale: 0.9,
            child: Container(
              width: 37,
              height: 37,
              decoration: const BoxDecoration(
                color: AppColors.sendButton,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.send_rounded,
                size: 18,
                color: AppColors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
