# Backend Quick Start: Agora Video Publisher

## 🎯 What You Need to Build

A **video publisher service** that joins Agora channels and streams recorded videos as if they were live feeds.

---

## 📋 Minimum Requirements

### 1. Update Your API Endpoint

**Endpoint:** `POST /api/calls/agora-token`

**What to add:**

```javascript
// BEFORE (what you have now):
POST /api/calls/agora-token { partnerId }
→ Returns { channel, token, uid }

// AFTER (what you need):
POST /api/calls/agora-token { partnerId }
→ Returns { channel, token, uid }
→ ALSO triggers video publisher service (async)
```

**Code snippet:**

```javascript
router.post('/agora-token', async (req, res) => {
  const { partnerId } = req.body;
  const userId = req.user.id;
  
  // Generate channel and token (you already have this)
  const channelName = `call_${Date.now()}_${randomId()}`;
  const token = generateAgoraToken(channelName, uidFromUserId(userId));
  
  // ⭐ NEW: Check if partner is fake
  const partner = await Partner.findById(partnerId);
  if (partner.isFake || (partner.isReal && partner.isOnCall)) {
    // Get video URL
    const videoUrl = await getPartnerFallbackVideo(partnerId);
    
    // ⭐ NEW: Trigger video publisher (async - don't wait!)
    await queue.add('publish-video', {
      channelName,
      partnerId,
      videoUrl,
      userId
    });
  }
  
  // Return to client immediately
  res.json({ channel: channelName, token, uid: null });
});
```

### 2. Create Video Publisher Service

**New standalone service** (separate from your main API):

```javascript
// publisher-worker.js
const AgoraRTC = require('agora-rtc-sdk-ng');

async function publishVideo({ channelName, partnerId, videoUrl }) {
  // 1. Derive partner's UID (MUST match client calculation!)
  const uid = uidFromPartnerId(partnerId);
  
  // 2. Generate token for publisher
  const token = generateAgoraToken(channelName, uid, 'publisher');
  
  // 3. Join Agora channel
  const client = AgoraRTC.createClient({ mode: 'live', codec: 'vp8' });
  await client.setClientRole('host');
  await client.join(AGORA_APP_ID, channelName, token, uid);
  
  // 4. Create video track from URL
  const videoTrack = await createVideoTrackFromUrl(videoUrl);
  
  // 5. Publish to channel
  await client.publish([videoTrack]);
  
  // 6. Wait for video to end, then leave
  videoTrack.on('track-ended', () => client.leave());
}

// CRITICAL: UID derivation MUST match client!
function uidFromPartnerId(partnerId) {
  const tail = partnerId.length > 8 
    ? partnerId.slice(-8) 
    : partnerId;
  return parseInt(tail, 16);
}
```

### 3. Set Up Job Queue

Use **Redis + Bull** (or any job queue):

```bash
npm install bull redis
```

```javascript
// queue.js
const Queue = require('bull');

const videoQueue = new Queue('video-calls', 'redis://localhost:6379');

// Producer (in your API)
videoQueue.add({ channelName, partnerId, videoUrl });

// Worker (in publisher service)
videoQueue.process(async (job) => {
  await publishVideo(job.data);
});
```

---

## 🔧 Installation Steps

### Step 1: Install Dependencies

```bash
# In your video publisher service directory
npm install agora-rtc-sdk-ng bull redis agora-access-token
```

**OR for Python:**

```bash
pip install agora-python-sdk celery redis agora-token-builder opencv-python
```

### Step 2: Set Environment Variables

```bash
AGORA_APP_ID=your_app_id_here
AGORA_APP_CERTIFICATE=your_certificate_here
REDIS_HOST=localhost
REDIS_PORT=6379
```

### Step 3: Deploy Services

```bash
# Start Redis
docker run -d -p 6379:6379 redis

# Start video publisher worker
node publisher-worker.js

# Your existing API server continues running
npm start
```

---

## 🎨 Architecture Diagram

```
Flutter App                Your API Server           Video Publisher
     |                           |                         |
     |-- POST /agora-token ----->|                         |
     |                           |-- Add to Queue -------->|
     |<-- { channel, token } ----|                         |
     |                           |                         |
     |                                                     |
     |-- Join Agora Channel ---->|                         |
     |                           |                         |
     |                                   Join Agora ------>|
     |                                   as partner ------>|
     |                                   Publish video ---->|
     |<---------- See remote user (video publisher) -------|
     |<---------- Live video streaming via Agora ----------|
```

---

## 🔑 Critical Requirements

### 1. UID Derivation (MOST IMPORTANT!)

The UID calculation **MUST BE IDENTICAL** on client and server:

**Client (Dart):**
```dart
int agoraUidFromId(String id) {
  final tail = id.length > 8 ? id.substring(id.length - 8) : id;
  return int.parse(tail, radix: 16);
}
```

**Server (JavaScript):**
```javascript
function uidFromPartnerId(partnerId) {
  const tail = partnerId.length > 8 ? partnerId.slice(-8) : partnerId;
  return parseInt(tail, 16);
}
```

**Example:**
- Partner ID: `"6b0e9809f4645b4a7d3ae166"`
- Derived UID: `2100781414` (must be same on both sides!)

### 2. Token Generation

```javascript
const { RtcTokenBuilder, RtcRole } = require('agora-access-token');

function generateAgoraToken(channel, uid, role = 'publisher') {
  const privilegeExpiredTs = Math.floor(Date.now() / 1000) + 3600; // 1 hour
  
  return RtcTokenBuilder.buildTokenWithUid(
    AGORA_APP_ID,
    AGORA_APP_CERTIFICATE,
    channel,
    uid,
    role === 'publisher' ? RtcRole.PUBLISHER : RtcRole.SUBSCRIBER,
    privilegeExpiredTs
  );
}
```

### 3. Video Streaming

The hardest part is converting a video URL to a live Agora stream. Options:

**Option A: Use Agora Web SDK with Canvas**
```javascript
const video = document.createElement('video');
video.src = videoUrl;
video.play();

const canvas = document.createElement('canvas');
const ctx = canvas.getContext('2d');

// Capture frames and create track
const stream = canvas.captureStream(30); // 30 fps
const track = stream.getVideoTracks()[0];
const agoraTrack = AgoraRTC.createCustomVideoTrack({ mediaStreamTrack: track });
```

**Option B: Use FFmpeg + RTMP** (more reliable)
```bash
# Stream video file to RTMP
ffmpeg -re -i video.mp4 -c:v libx264 -preset veryfast \
  -f flv rtmp://localhost/live/stream_key

# Then consume RTMP in Agora
```

**Option C: Use Agora's Native SDK** (best performance)
- Requires native Node.js module
- Directly feeds video frames to Agora
- Most complex but most reliable

---

## 🧪 Testing Checklist

After implementation, verify:

- [ ] API endpoint returns channel + token
- [ ] Video publisher receives job from queue
- [ ] Publisher joins Agora with correct UID
- [ ] Client sees "Remote user joined" event
- [ ] Client displays Agora remote view (not video player)
- [ ] Video streams smoothly
- [ ] Publisher leaves when video ends
- [ ] Client receives "Remote user left" event
- [ ] Call ends properly

---

## 🚨 Common Issues & Solutions

### Issue 1: "Remote user never joins"
**Cause:** UID mismatch or publisher not joining  
**Fix:** Verify UID derivation is identical on both sides

### Issue 2: "Client times out waiting"
**Cause:** Publisher service not running or queue not processing  
**Fix:** Check Redis connection and worker logs

### Issue 3: "Video is choppy/laggy"
**Cause:** Inefficient video streaming  
**Fix:** Pre-transcode videos to optimal format, use proper bitrate

### Issue 4: "Token invalid"
**Cause:** Wrong role or expired token  
**Fix:** Use PUBLISHER role, check certificate, verify expiration time

### Issue 5: "Multiple calls interfere"
**Cause:** Shared resources or UID collision  
**Fix:** Ensure unique channel names, proper cleanup

---

## 📊 Monitoring

Track these metrics:

```javascript
// Example monitoring
const metrics = {
  activePublishers: 0,
  successfulPublishes: 0,
  failedPublishes: 0,
  averageJoinTime: 0,
  queueLength: 0
};

// Log on each publish
console.log(`[Metrics] Active: ${metrics.activePublishers}, Success: ${metrics.successfulPublishes}`);
```

---

## 💰 Cost Estimate

Agora pricing (approximate):
- **SD Video**: $0.99 per 1,000 minutes
- **HD Video**: $3.99 per 1,000 minutes

**Example:**
- 50 fake calls/day × 2 min average = 100 min/day
- Monthly: 100 × 30 = 3,000 minutes
- **Cost: ~$3/month** (SD quality)

---

## 🎯 Minimum Viable Implementation

If you need to launch quickly:

1. **API Update** (30 minutes)
   - Add queue trigger to `/agora-token` endpoint
   
2. **Basic Publisher** (2-4 hours)
   - Simple video publisher that joins Agora
   - Uses pre-transcoded videos
   
3. **Queue Setup** (1 hour)
   - Redis + Bull for job processing
   
4. **Testing** (2 hours)
   - End-to-end verification
   
**Total: ~1 day of development**

---

## 📚 Resources

- **Full Implementation Guide**: See `BACKEND_IMPLEMENTATION_GUIDE.md`
- **Agora Docs**: https://docs.agora.io
- **Token Builder**: https://www.npmjs.com/package/agora-access-token
- **Bull Queue**: https://github.com/OptimalBits/bull

---

## 🆘 Need Help?

1. Check logs in video publisher service
2. Verify UID derivation matches client
3. Test with Agora's debug console
4. Monitor Agora dashboard for connection stats
5. Review `BACKEND_IMPLEMENTATION_GUIDE.md` for detailed examples

---

## ✅ Deployment Checklist

Before going to production:

- [ ] Video publisher service deployed
- [ ] Redis running and accessible
- [ ] Environment variables set
- [ ] API endpoint updated
- [ ] UID derivation verified
- [ ] End-to-end testing complete
- [ ] Monitoring set up
- [ ] Error logging configured
- [ ] Scaling plan ready
- [ ] Agora usage alerts configured

---

**Ready to implement? Start with updating your API endpoint, then build the publisher service!**
