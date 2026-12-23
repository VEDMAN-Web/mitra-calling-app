import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/chat_log.dart';
import '../../core/router/app_router.dart';
import '../../data/models/chat_preview.dart';
import '../../data/repositories/chat_repository.dart';
import '../home/home_actions.dart';

T? _maybeRead<T>(BuildContext context) {
  try {
    return context.read<T>();
  } catch (_) {
    return null;
  }
}

/// Finds the existing conversation with [partnerId] (checking loaded chats
/// first, then `GET /api/chats`) and navigates to the existing
/// [ChatDetailsScreen]. Opens an empty conversation if none exists yet.
Future<void> openPartnerChat(
  BuildContext context, {
  required String partnerId,
  required String name,
  String avatar = '',
  String? conversationId,
  bool rootNavigator = false,
}) async {
  if (partnerId.isEmpty) return;
  final navigator = Navigator.of(context, rootNavigator: rootNavigator);
  final messenger = ScaffoldMessenger.of(context);
  final chatRepo = context.read<ChatRepository>();
  final loadedChats = _maybeRead<HomeActions>(context)?.loadedChats ?? const [];

  ChatPreview? found;
  for (final chat in loadedChats) {
    if (chat.partnerId == partnerId) {
      found = chat;
      break;
    }
  }
  final knownId = conversationId?.trim() ?? '';
  if (knownId.isEmpty) {
    try {
      found ??= await chatRepo.findChatWithPartner(partnerId);
    } catch (e, stack) {
      ChatLog.failure('opening the chat with $partnerId failed', e, stack);
      if (context.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(AppStrings.chatOpenFailed)));
      }
      return;
    }
  }
  if (!context.mounted) return;
  final resolvedId = knownId.isNotEmpty ? knownId : (found?.id ?? '');
  final chat = ChatPreview(
    id: resolvedId,
    partnerId: partnerId,
    name: name.trim().isNotEmpty ? name : found?.name ?? '',
    avatar: avatar.trim().isNotEmpty ? avatar : found?.avatar ?? '',
    message: found?.message ?? '',
    time: found?.time ?? '',
    unread: found?.unread ?? 0,
  );
  await navigator.pushNamed(AppRoutes.chatDetails, arguments: chat);
}
