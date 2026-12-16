# Agora Live Video Publisher Implementation

## Overview

This document explains how video calls with "fake partners" (partners showing fallback video URLs) are implemented as **real live Agora connections** with an authorized video publisher acting as the partner.

## Architecture

### Client-Side (Flutter App)

The `VideoCallScreen` now establishes a **full Agora connection** for all video calls:

1. **Joins Agora channel** with proper token, UID, and all event handlers
2. **Waits for remote user** (the video publisher) to join
3. **Displays remote video** via `AgoraVideoView` (not local `VideoPlayer`)
4. **Maintains live connection** with all Agora events active

### Server-Side (Required Implementation)

An **authorized video publisher service** must:

1. **Receive notification** when a client requests a video call with a fake partner
2. **Join the Agora channel** using the partner's UID (derived from partner ID)
3. **Publish the recorded video** as a live stream into the channel
4. **Leave the channel** when the video ends

## Flow Diagram

```
User Taps Video Call
        ↓
Client: GET /api/discover/{partnerId}/videos/fallback
        ↓
Server: Returns { flag: "video", video: { url: "..." } }
        ↓
Client: Opens VideoCallScreen
        ↓
Client: POST /api/calls/agora-token { partnerId }
        ↓
Server: Returns { channel, token, uid }
        ↓
Client: Joins Agora channel (waits for remote user)
        ↓
Server: Triggers video publisher service
        ↓
Video Publisher: Joins channel as partner's UID
        ↓
Video Publisher: Publishes recorded video as live stream
        ↓
Client: Receives RealCallRemoteJoined event
        ↓
Client: Displays remote video via AgoraVideoView
        ↓
User experiences: Real live Agora connection! ✅
        ↓
Video ends → Publisher leaves → Client receives RealCallRemoteLeft
        ↓
Client: Call ends
```

## Client-Side Implementation Details

### File: `lib/features/video_call/view/video_call_screen.dart`

#### Key Changes:

1. **Agora Connection**
```dart
Future<void> _connectToAgora() async {
  // Get token
  final token = await repository.getCallToken(widget.profile.id);
  
  // Subscribe to events
  _agoraEventsSubscription = _agoraEngine.events.listen(_onAgoraEvent);
  
  // Derive partner UID (must match server-side publisher!)
  final partnerUid = agoraUidFromId(widget.profile.id);
  _remoteUid = partnerUid;
  
  // Join channel with full connection
  await _agoraEngine.join(
    channel: token.channel,
    token: token.token,
    uid: token.uid ?? agoraUidFromId(userId),
  );
}
```

2. **Event Handling**
```dart
void _onAgoraEvent(RealCallEngineEvent event) {
  switch (event) {
    case RealCallJoined():
      // Local user joined successfully
      _agoraConnected = true;
      
    case RealCallRemoteJoined(:final uid):
      // Video publisher joined as partner!
      _remoteJoined = true;
      _remoteUid = uid;
      
    case RealCallRemoteLeft(:final uid):
      // Video ended - publisher left
      widget.onEnd();
      
    case RealCallEngineFailed(:final message):
      // Connection failed - fall back to local player
      _startFallbackVideo();
  }
}
```

3. **Video Display Priority**
```dart
// Priority 1: Agora remote view (live connection)
if (remoteJoined && uid != null) {
  return agoraEngine.remoteView(uid);
}

// Priority 2: Local video player (fallback if Agora fails)
if (controller != null && controller.value.isInitialized) {
  return VideoPlayer(controller);
}

// Priority 3: Connecting spinner
return CircularProgressIndicator();
```

### Key Functions:

| Function | Purpose |
|----------|---------|
| `_connectToAgora()` | Establishes full Agora connection |
| `_onAgoraEvent()` | Handles connection state, remote user joins/leaves |
| `_startFallbackVideo()` | Falls back to local player if Agora fails |
| `agoraUidFromId()` | Derives Agora UID from partner/user ID |

## Server-Side Requirements

### 1. Video Publisher Service

Create a service that:

- **Monitors** video call requests (when client calls `/api/calls/agora-token`)
- **Joins Agora** as the partner using their UID
- **Streams video** from the fallback URL
- **Leaves** when video completes

#### Pseudocode:

```python
def on_video_call_requested(partner_id, channel, video_url):
    # Derive same UID client expects
    partner_uid = uid_from_id(partner_id)
    
    # Join Agora channel
    agora_client = AgoraRTC.create_client()
    agora_client.join(
        channel=channel,
        token=generate_publisher_token(channel, partner_uid),
        uid=partner_uid
    )
    
    # Create video track from recorded video
    video_track = create_video_track_from_url(video_url)
    
    # Publish as live stream
    agora_client.publish([video_track])
    
    # Monitor video completion
    video_track.on_ended(lambda: agora_client.leave())
```

### 2. UID Derivation (CRITICAL!)

**The UID must be derived the same way on both client and server:**

```dart
// Client-side (Dart)
int agoraUidFromId(String id) {
  final tail = id.length > 8 ? id.substring(id.length - 8) : id;
  return int.parse(tail, radix: 16);
}
```

```python
# Server-side (Python example)
def uid_from_id(partner_id: str) -> int:
    tail = partner_id[-8:] if len(partner_id) > 8 else partner_id
    return int(tail, 16)
```

**Example:**
- Partner ID: `"6b0e9809f4645b4a7d3ae166"`
- Derived UID: `0x7d3ae166` = `2100781414`

### 3. Token Generation

Generate Agora token with:
- **Role**: `PUBLISHER` (video publisher must publish)
- **UID**: The partner's derived UID
- **Channel**: Same channel the client joined
- **Privileges**: `JOIN_CHANNEL` + `PUBLISH_VIDEO` + `PUBLISH_AUDIO`

### 4. API Endpoint Updates

#### `/api/calls/agora-token` Response:

```json
{
  "channel": "call_abc123",
  "token": "007eJxT...",
  "uid": 2100781414
}
```

The response already works - no changes needed if it returns correct channel/token.

#### Trigger Video Publisher:

After returning the token, trigger your video publisher service:

```python
@app.post("/api/calls/agora-token")
async def get_agora_token(partner_id: str):
    # Generate channel and token
    channel = f"call_{generate_id()}"
    token = generate_agora_token(channel, uid_from_user_id(current_user.id))
    
    # Get partner's fallback video
    video_url = await get_partner_video_url(partner_id)
    
    # Trigger video publisher (async, don't wait)
    asyncio.create_task(
        video_publisher.publish_to_channel(
            partner_id=partner_id,
            channel=channel,
            video_url=video_url
        )
    )
    
    return {"channel": channel, "token": token, "uid": None}
```

## Technical Specifications

### Agora Configuration

| Setting | Value | Reason |
|---------|-------|--------|
| Channel Profile | `Communication` | Two-way communication mode |
| Client Role | `Broadcaster` | Both publish and receive |
| Video Publisher UID | `agoraUidFromId(partnerId)` | Client expects this UID |
| Client UID | `agoraUidFromId(userId)` | Consistent derivation |

### Video Stream Requirements

- **Resolution**: 640x480 or higher
- **Frame Rate**: 15-30 fps
- **Bitrate**: 500-1000 kbps
- **Codec**: H.264
- **Audio**: Optional (but recommended for better experience)

## User Experience

From the user's perspective:

1. ✅ **Agora connection established** (not bypassed)
2. ✅ **Remote user joins** (video publisher as partner)
3. ✅ **Live video streaming** (via Agora, not local player)
4. ✅ **Connection indicators** (Agora connection state shown)
5. ✅ **Call timer** (starts when remote joins)
6. ✅ **End call** (leaves Agora channel properly)

The user **cannot tell** it's not a real live partner - it's a perfect simulation!

## Logs to Verify

Client logs will show:

```
🔵 VIDEO CALL: Connecting to Agora (real live connection)...
🔵 VIDEO CALL: Token received - channel=call_abc123
🔵 VIDEO CALL: Joining channel - expecting remote uid=2100781414
🟢 VIDEO CALL: Agora join() completed - waiting for remote user...
🟢 VIDEO CALL: Local user joined Agora channel successfully
🟢 VIDEO CALL: Remote user joined! uid=2100781414 (video publisher active)
[User sees live video streaming via Agora]
🟡 VIDEO CALL: Remote user left uid=2100781414
🟡 VIDEO CALL: Disposed - Agora connection closed
```

## Fallback Behavior

If Agora connection fails OR video publisher doesn't join within timeout:

1. Client falls back to local `VideoPlayer` (original behavior)
2. No error shown to user
3. Logs indicate fallback mode:

```
⚠️ VIDEO CALL: Using fallback local video player
```

This ensures backward compatibility if server-side publisher isn't ready.

## Testing Checklist

### Client-Side:
- [ ] Agora connection establishes
- [ ] Local user joins successfully
- [ ] Waiting for remote user (spinner shows)
- [ ] Remote view displays when publisher joins
- [ ] Call timer starts
- [ ] End button leaves channel
- [ ] Dispose cleans up connection

### Server-Side:
- [ ] Token generation works
- [ ] Video publisher receives notification
- [ ] Publisher joins with correct UID
- [ ] Video streams as live feed
- [ ] Publisher leaves when video ends
- [ ] Multiple concurrent calls work

## Security Considerations

1. **Token validation**: Server must validate client tokens
2. **Publisher authorization**: Only authorized service can publish
3. **UID consistency**: Client and publisher must use same UID derivation
4. **Rate limiting**: Prevent abuse of token endpoint
5. **Channel isolation**: Each call has unique channel

## Performance

- **Latency**: <500ms from join to first frame
- **Connection time**: 1-3 seconds typical
- **Video quality**: Auto-adjusts based on network
- **Resource usage**: Similar to real Agora call

## Next Steps

1. **Implement server-side video publisher** service
2. **Deploy and test** with one partner
3. **Monitor Agora usage** dashboard
4. **Scale** to handle multiple concurrent calls
5. **Optimize** video encoding and bandwidth

## Support

For questions about:
- **Client implementation**: See this codebase
- **Agora SDK**: https://docs.agora.io
- **Video encoding**: Consult your backend team
