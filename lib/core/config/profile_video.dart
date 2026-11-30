import '../media/drive_url.dart';

/// Profile video shown on the Profile Details screen.
///
/// This is the shared Drive file
/// https://drive.google.com/file/d/16ND7h2Ttfu1w3sQisbE5aFkguhXGwTEk/view
/// (set to "Anyone with the link"). The /view link is a web page, not a
/// video, so the player uses Drive's direct-download address for the same
/// file id, which serves the raw MP4.
const String profileVideoDriveId = '16ND7h2Ttfu1w3sQisbE5aFkguhXGwTEk';

final String profileVideoUrl = driveDirectUrl(profileVideoDriveId);
