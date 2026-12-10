import 'package:equatable/equatable.dart';

/// One reel: a vertical video plus the profile that posted it.
/// Dummy data for now; later this is mapped from the Reels API.
class ReelModel extends Equatable {
  const ReelModel({
    required this.id,
    required this.videoUrl,
    required this.userName,
    required this.userAge,
    required this.avatarUrl,
    required this.caption,
    this.isOnline = true,
    this.isFavorited = false,
  });

  final String id;
  final String videoUrl;
  final String userName;
  final int userAge;
  final String avatarUrl;
  final String caption;
  final bool isOnline;
  final bool isFavorited;

  ReelModel copyWith({bool? isFavorited}) => ReelModel(
    id: id,
    videoUrl: videoUrl,
    userName: userName,
    userAge: userAge,
    avatarUrl: avatarUrl,
    caption: caption,
    isOnline: isOnline,
    isFavorited: isFavorited ?? this.isFavorited,
  );

  @override
  List<Object?> get props => [id, isFavorited, isOnline];
}

/// Placeholder source of reels. Replace [load] with the API call later.
class DummyReels {
  DummyReels._();

  static const _base =
      'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample';

  static Future<List<ReelModel>> load() async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    return const [
      ReelModel(
        id: 'r1',
        videoUrl: '$_base/ForBiggerBlazes.mp4',
        userName: 'Aanya',
        userAge: 24,
        avatarUrl: 'https://i.pravatar.cc/150?img=47',
        caption: 'Good vibes only ✨',
      ),
      ReelModel(
        id: 'r2',
        videoUrl: '$_base/ForBiggerEscapes.mp4',
        userName: 'Riya',
        userAge: 22,
        avatarUrl: 'https://i.pravatar.cc/150?img=45',
        caption: 'Weekend mood 🌸',
        isOnline: false,
      ),
      ReelModel(
        id: 'r3',
        videoUrl: '$_base/ForBiggerFun.mp4',
        userName: 'Meera',
        userAge: 26,
        avatarUrl: 'https://i.pravatar.cc/150?img=44',
        caption: 'Let\'s talk about anything 💬',
      ),
      ReelModel(
        id: 'r4',
        videoUrl: '$_base/ForBiggerJoyrides.mp4',
        userName: 'Kavya',
        userAge: 23,
        avatarUrl: 'https://i.pravatar.cc/150?img=32',
        caption: 'Say hi, I don\'t bite 😄',
      ),
    ];
  }
}
