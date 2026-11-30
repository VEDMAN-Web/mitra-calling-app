/// Google Drive share links (`/file/d/<id>/view`, `open?id=<id>`) open a web
/// page, not a video. Drive serves the raw file for the same id at its
/// direct-download address, which video players can stream.
///
/// `confirm=t`: for larger files Drive otherwise answers with its "Virus
/// scan warning" HTML page instead of the video, which no player can open
/// (the call then showed "video unavailable" for a valid video URL).
String driveDirectUrl(String fileId) =>
    'https://drive.usercontent.google.com/download?id=$fileId&export=download&confirm=t';

/// The Drive file id inside a share link, or null if [url] is not one.
String? driveFileId(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return null;
  final host = uri.host;
  if (host != 'drive.google.com' && host != 'drive.usercontent.google.com') {
    return null;
  }
  final segments = uri.pathSegments;
  final d = segments.indexOf('d');
  if (d >= 0 && d + 1 < segments.length && segments[d + 1].isNotEmpty) {
    return segments[d + 1];
  }
  final id = uri.queryParameters['id'];
  return id == null || id.isEmpty ? null : id;
}

/// A URL a video player can open: Drive share links become direct-download
/// links; other http(s) links are kept as they are; anything else is null.
String? playableVideoUrl(String url) {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return null;
  final id = driveFileId(trimmed);
  if (id != null) return driveDirectUrl(id);
  final uri = Uri.tryParse(trimmed);
  if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
    return null;
  }
  return trimmed;
}
