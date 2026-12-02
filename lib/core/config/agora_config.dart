/// Agora project settings for real video calls. The App ID is not secret
/// (the backend signs each call's token with its own App Certificate) and is
/// not sent by any API, so it lives here. Override per build with
/// `--dart-define=AGORA_APP_ID=...`.
class AgoraConfig {
  AgoraConfig._();

  static const String appId = String.fromEnvironment(
    'AGORA_APP_ID',
    defaultValue: '4dcbe54eb3ff40718ea78f89487b63a8',
  );
}
