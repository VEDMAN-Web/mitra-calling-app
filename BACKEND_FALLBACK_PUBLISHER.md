# Fallback video publisher (backend)

The Flutter app no longer plays the fallback video itself. It joins an Agora
channel as a viewer and renders whatever the backend publishes there. **Until
this is built, fallback video calls show "Connecting" for 20 seconds and then
fail.**

## What the app does

1. A real partner does not answer within 10 s, or declines or hangs up before
   answering. The app ends the ringing call with `call:end` when it is still
   open. Partners who are on another call, or not real, skip the ringing.
2. The app opens the video call screen and calls
   `POST /api/calls/agora-token` with `{ "partnerId": "..." }`.
3. It joins the returned channel: profile `LIVE_BROADCASTING`, role
   **audience**. It publishes nothing.
4. When the publisher's video arrives, the app shows it and starts the timer.
   With no video after 20 s it shows a connection error.
5. When the publisher leaves, the app closes the call.

The app never requests or plays a video URL. It no longer calls
`/api/discover/{partnerId}/videos`, `/videos/fallback` or `/videos/watched`.

## What the backend must do in `POST /api/calls/agora-token`

Response:

```json
{ "callId": "<call record id>", "channel": "fallback_<unique per request>", "token": "<viewer token>", "uid": 12345, "publisherUid": 999999 }
```

- `channel`: new for every request, so users never share a stream.
- `token`: for this channel and this `uid`. Subscriber role is enough.
- `uid`: optional. Without it the app joins as `uidFromId(userId)`.
- `publisherUid`: the app shows only this uid's video.
- When the call screen closes, the app sends
  `POST /api/calls/agora-publisher/stop` with `{ "callId": "..." }`.
- Once the app has joined the channel it emits `call:joined {callId}` on the
  chat socket, which starts billing.

Then start the publisher in the same channel. The backend chooses which of the
partner's videos to play, and records it as watched itself. The publisher uid
must differ from the viewer uid.

## Publisher: Agora Cloud Player (Media Pull)

No media server of your own is needed. Reference:
https://docs.agora.io/en/api-reference/api-ref/media-pull

```
POST https://api.agora.io/{region}/v1/projects/{appId}/cloud-player/players
Authorization: Basic base64(customerId:customerSecret)
Content-Type: application/json

{
  "player": {
    "streamUrl": "https://your-cdn.example/video.mp4",
    "channelName": "<channel>",
    "uid": <publisher uid>,
    "token": "<publisher token for that uid>",
    "idleTimeout": 5,
    "repeatTime": 1,
    "name": "<channel>"
  }
}
```

- `region` is `cn`, `ap`, `na` or `eu`; pick the one where the video is hosted.
- Cloud Player must be enabled for the Agora project. Otherwise the create
  request returns 403 and Agora has to enable it.
- Customer ID and Secret come from "RESTful API Keys" in the Agora Console.
  Keep them on the server only.
- `streamUrl` must be a direct HTTPS link to the file. MP4 with H.264 video and
  AAC audio is a safe choice. Google Drive links are unreliable for this.
- The default limit is 20 players running at once per project.

## Ending

- When the file finishes, the player becomes idle and is removed after
  `idleTimeout`. The app then sees it leave and closes the call.
- When the user ends early, the app leaves the channel but the player keeps
  playing. To stop paying for it, delete it when the viewer leaves (Agora
  channel event notifications):
  `DELETE https://api.agora.io/{region}/v1/projects/{appId}/cloud-player/players/{id}`

## Billing and call history

Billing starts on `call:joined` and the stop request is the only end signal the
app sends, so stop must also end billing and write the call history. The ringing
real call is ended before the video starts.

## Check it works

In the Android log, `publisher joined uid=...` followed by
`publisher video ... remoteVideoStateDecoding` means the stream is reaching the
app.
