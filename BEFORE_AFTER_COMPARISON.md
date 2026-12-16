# Before vs After: Backend Changes for Agora Video Publisher

## 🔄 Architecture Comparison

### BEFORE (Current State)

```
┌─────────────────┐
│  Flutter App    │
└────────┬────────┘
         │
         │ POST /api/calls/agora-token { partnerId }
         ↓
┌─────────────────┐
│  API Server     │
│                 │
│  - Generate     │
│    channel      │
│  - Generate     │
│    token        │
│  - Return to    │
│    client       │
└────────┬────────┘
         │
         │ { channel, token }
         ↓
┌─────────────────┐
│  Flutter App    │
│                 │
│  - Joins Agora  │
│  - Plays local  │
│    video file   │
│  - Shows in     │
│    VideoPlayer  │
└─────────────────┘

❌ Problem: Video plays locally, not through Agora
❌ No real connection to partner
❌ Not a "live" experience
```

### AFTER (New Implementation)

```
┌─────────────────┐
│  Flutter App    │
└────────┬────────┘
         │
         │ POST /api/calls/agora-token { partnerId }
         ↓
┌─────────────────┐
│  API Server     │
│                 │
│  - Generate     │
│    channel      │
│  - Generate     │
│    token        │
│  - Return       │
│  - ⭐ Trigger  │
│    Publisher    │
└────────┬────────┘
         │
         ├─────────────────────┬─────────────────────┐
         │                     │                     │
         │                     │                     │
         ↓                     ↓                     ↓
┌─────────────────┐   ┌──────────────┐   ┌─────────────────┐
│  Flutter App    │   │ Redis Queue  │   │ Video Publisher │
│                 │   │              │   │   Service       │
│  - Joins Agora  │   │  - Stores    │   │                 │
│  - Waits for    │   │    jobs      │   │  - Gets job     │
│    remote user  │   │              │   │  - Joins Agora  │
│                 │   └──────────────┘   │    as partner   │
│                 │                      │  - Publishes    │
│                 │                      │    video stream │
│                 │                      └────────┬────────┘
│                 │                               │
│                 │        Agora Channel          │
│                 ├───────────────────────────────┤
│                 │                               │
│  ✅ Displays   │◄──────── Live Video ──────────┤
│     remote     │          Streaming            │
│     video      │                               │
└─────────────────┘                               │
                                                  │
✅ Video streams through Agora                   │
✅ Real connection to "partner" (publisher)       │
✅ True "live" experience                         │
```

---

## 📝 Code Changes Required

### 1. API Endpoint: `/api/calls/agora-token`

#### BEFORE

```javascript
router.post('/agora-token', async (req, res) => {
  const { partnerId } = req.body;
  const userId = req.user.id;
  
  // Generate channel
  const channelName = `call_${Date.now()}_${randomId()}`;
  
  // Generate token
  const token = generateAgoraToken(channelName, uidFromUserId(userId));
  
  // Return immediately
  res.json({
    channel: channelName,
    token: token,
    uid: null
  });
});
```

#### AFTER

```javascript
router.post('/agora-token', async (req, res) => {
  const { partnerId } = req.body;
  const userId = req.user.id;
  
  // Generate channel
  const channelName = `call_${Date.now()}_${randomId()}`;
  
  // Generate token
  const token = generateAgoraToken(channelName, uidFromUserId(userId));
  
  // ⭐ NEW: Check if partner is fake
  const partner = await Partner.findById(partnerId);
  const isFakePartner = partner.isFake || (partner.isReal && partner.isOnCall);
  
  // ⭐ NEW: Trigger video publisher for fake partners
  if (isFakePartner) {
    const videoUrl = await getPartnerFallbackVideo(partnerId);
    
    if (videoUrl) {
      // Queue video publisher job (async - don't block response)
      await videoPublisherQueue.add({
        channelName,
        partnerId,
        videoUrl,
        userId
      });
      
      console.log(`Queued video publisher: channel=${channelName}`);
    }
  }
  
  // Return immediately (don't wait for publisher)
  res.json({
    channel: channelName,
    token: token,
    uid: null
  });
});
```

**What Changed:**
- ✅ Added check for fake partners
- ✅ Queues video publisher job
- ✅ Response still returns immediately (no delay for client)

---

### 2. NEW Component: Video Publisher Service

#### BEFORE
```
❌ Doesn't exist
```

#### AFTER
```javascript
// NEW FILE: video-publisher-service.js

const AgoraRTC = require('agora-rtc-sdk-ng');
const Queue = require('bull');

// Initialize queue
const queue = new Queue('video-calls', 'redis://localhost:6379');

// Process video publishing jobs
queue.process(async (job) => {
  const { channelName, partnerId, videoUrl, userId } = job.data;
  
  // 1. Derive partner's UID
  const uid = uidFromPartnerId(partnerId);
  
  // 2. Generate token for publisher
  const token = generateAgoraToken(channelName, uid, 'publisher');
  
  // 3. Create Agora client
  const client = AgoraRTC.createClient({ mode: 'live', codec: 'vp8' });
  await client.setClientRole('host');
  
  // 4. Join channel
  await client.join(AGORA_APP_ID, channelName, token, uid);
  console.log(`Publisher joined: channel=${channelName}, uid=${uid}`);
  
  // 5. Create and publish video track
  const videoTrack = await createVideoTrackFromUrl(videoUrl);
  await client.publish([videoTrack]);
  console.log(`Video published to channel=${channelName}`);
  
  // 6. Leave when video ends
  videoTrack.on('track-ended', async () => {
    await client.leave();
    console.log(`Publisher left: channel=${channelName}`);
  });
});

console.log('Video publisher service started');
```

**What's New:**
- ✅ Completely new service
- ✅ Runs as separate process
- ✅ Consumes jobs from Redis queue
- ✅ Joins Agora as the "partner"
- ✅ Streams video as live feed

---

### 3. NEW Helper Functions

#### UID Derivation (CRITICAL!)

```javascript
// BEFORE: Doesn't exist in backend

// AFTER: Must match client-side exactly!
function uidFromPartnerId(partnerId) {
  // Take last 8 characters of Mongo ID
  const tail = partnerId.length > 8 
    ? partnerId.slice(-8) 
    : partnerId;
  
  // Convert hex to integer
  return parseInt(tail, 16);
}

// Example:
// partnerId: "6b0e9809f4645b4a7d3ae166"
// tail: "7d3ae166"
// uid: 2100781414
```

#### Token Generation for Publisher

```javascript
// BEFORE: Only generate tokens for clients

// AFTER: Also generate tokens for publisher
function generateAgoraToken(channel, uid, role = 'publisher') {
  const { RtcTokenBuilder, RtcRole } = require('agora-access-token');
  
  const privilegeExpiredTs = Math.floor(Date.now() / 1000) + 3600;
  const roleType = role === 'publisher' 
    ? RtcRole.PUBLISHER    // ⭐ NEW: Publisher can publish video
    : RtcRole.SUBSCRIBER;  // Client can receive
  
  return RtcTokenBuilder.buildTokenWithUid(
    process.env.AGORA_APP_ID,
    process.env.AGORA_APP_CERTIFICATE,
    channel,
    uid,
    roleType,
    privilegeExpiredTs
  );
}
```

---

## 🔧 Infrastructure Changes

### NEW Components to Deploy

#### BEFORE
```
✅ API Server (already running)
✅ Database (already running)
```

#### AFTER
```
✅ API Server (already running)
✅ Database (already running)
⭐ Redis (NEW - for job queue)
⭐ Video Publisher Service (NEW - processes jobs)
```

### Deployment Setup

#### Docker Compose Example

```yaml
# BEFORE: Just API server
services:
  api:
    image: your-api-server
    ports:
      - "3000:3000"

# AFTER: Add Redis + Publisher
services:
  api:
    image: your-api-server
    ports:
      - "3000:3000"
    environment:
      - REDIS_HOST=redis
  
  redis:  # ⭐ NEW
    image: redis:7-alpine
    ports:
      - "6379:6379"
  
  video-publisher:  # ⭐ NEW
    image: your-video-publisher
    environment:
      - AGORA_APP_ID=${AGORA_APP_ID}
      - AGORA_APP_CERTIFICATE=${AGORA_APP_CERTIFICATE}
      - REDIS_HOST=redis
    deploy:
      replicas: 2  # Scale as needed
```

---

## 📊 Database Changes

### NEW Table/Collection (Optional but Recommended)

```javascript
// BEFORE: No tracking of video publisher calls

// AFTER: Track active video calls
const VideoCall = {
  _id: ObjectId,
  channelName: String,
  userId: ObjectId,
  partnerId: ObjectId,
  
  // ⭐ NEW: Video publisher metadata
  publisherActive: Boolean,
  publisherUid: Number,
  videoUrl: String,
  
  startedAt: Date,
  endedAt: Date,
  status: String  // 'pending', 'active', 'completed', 'failed'
};
```

---

## 🔍 Data Flow Comparison

### BEFORE: Local Video Playback

```
1. User taps video call
   ↓
2. API returns { channel, token }
   ↓
3. Flutter joins Agora (waits forever for remote user)
   ↓
4. Flutter loads video URL in VideoPlayer
   ↓
5. Video plays locally (not through Agora)
   
❌ Agora connection exists but unused
❌ No remote user ever joins
❌ Not a "live" experience
```

### AFTER: Live Video Streaming

```
1. User taps video call
   ↓
2. API returns { channel, token }
   ↓
3. API queues video publisher job (async)
   ↓
4. Flutter joins Agora (waits for remote user)
   ↓
5. Video Publisher joins Agora as partner ⭐
   ↓
6. Flutter receives "remote user joined" event ⭐
   ↓
7. Video streams through Agora (live feed) ⭐
   ↓
8. Flutter displays via AgoraVideoView ⭐
   
✅ Full Agora connection
✅ Remote user present
✅ True "live" experience
```

---

## 💾 Environment Variables

### BEFORE
```bash
# API Server
DATABASE_URL=mongodb://...
JWT_SECRET=...
```

### AFTER
```bash
# API Server
DATABASE_URL=mongodb://...
JWT_SECRET=...
REDIS_HOST=localhost  # ⭐ NEW
REDIS_PORT=6379       # ⭐ NEW

# Video Publisher Service (NEW)
AGORA_APP_ID=...           # ⭐ NEW
AGORA_APP_CERTIFICATE=...  # ⭐ NEW
REDIS_HOST=localhost       # ⭐ NEW
REDIS_PORT=6379            # ⭐ NEW
```

---

## 📦 NPM Packages

### BEFORE
```json
{
  "dependencies": {
    "express": "^4.18.0",
    "mongoose": "^7.0.0"
  }
}
```

### AFTER
```json
{
  "dependencies": {
    "express": "^4.18.0",
    "mongoose": "^7.0.0",
    "bull": "^4.11.0",              // ⭐ NEW: Job queue
    "redis": "^4.6.0",              // ⭐ NEW: Redis client
    "agora-rtc-sdk-ng": "^4.19.0",  // ⭐ NEW: Agora Web SDK
    "agora-access-token": "^2.0.4"  // ⭐ NEW: Token generation
  }
}
```

---

## ⚙️ Configuration Files

### NEW: Redis Configuration

```javascript
// config/redis.js (NEW FILE)
const redis = require('redis');

const client = redis.createClient({
  host: process.env.REDIS_HOST || 'localhost',
  port: process.env.REDIS_PORT || 6379,
  retry_strategy: (options) => {
    if (options.error && options.error.code === 'ECONNREFUSED') {
      return new Error('Redis connection refused');
    }
    if (options.total_retry_time > 1000 * 60 * 60) {
      return new Error('Redis retry time exhausted');
    }
    if (options.attempt > 10) {
      return undefined;
    }
    return Math.min(options.attempt * 100, 3000);
  }
});

module.exports = client;
```

### NEW: Queue Configuration

```javascript
// config/queue.js (NEW FILE)
const Queue = require('bull');

const videoCallQueue = new Queue('video-calls', {
  redis: {
    host: process.env.REDIS_HOST || 'localhost',
    port: process.env.REDIS_PORT || 6379
  },
  defaultJobOptions: {
    attempts: 3,
    backoff: {
      type: 'exponential',
      delay: 2000
    },
    removeOnComplete: true,
    removeOnFail: false
  }
});

module.exports = videoCallQueue;
```

---

## 🧪 Testing Differences

### BEFORE
```bash
# Manual testing
1. Run API server
2. Open Flutter app
3. Tap video call
4. See local video playing

✅ Works but not "live"
```

### AFTER
```bash
# Manual testing
1. Run Redis
   docker run -d -p 6379:6379 redis

2. Run API server
   npm start

3. Run Video Publisher Service  # ⭐ NEW
   node video-publisher-worker.js

4. Open Flutter app
5. Tap video call
6. Wait for "Remote user joined" log  # ⭐ NEW
7. See Agora remote video  # ⭐ NEW

✅ True "live" experience through Agora
```

---

## 📈 Resource Usage

### BEFORE
```
CPU: Low (just API server)
RAM: ~200MB (API server)
Network: Minimal
Cost: $0 (Agora not really used)
```

### AFTER
```
CPU: Medium (API + Redis + Publisher)
RAM: ~500MB (API + Redis + Publisher × 2)
Network: Moderate (video streaming)
Cost: ~$3-10/month (Agora usage)
```

---

## 🚦 Migration Path

### Phase 1: Setup (Day 1)
- [ ] Install Redis
- [ ] Add Redis to API server
- [ ] Update `/agora-token` endpoint

### Phase 2: Build Publisher (Day 2-3)
- [ ] Create video publisher service
- [ ] Implement UID derivation
- [ ] Add token generation
- [ ] Test locally

### Phase 3: Deploy (Day 4)
- [ ] Deploy Redis to production
- [ ] Deploy publisher service
- [ ] Update API server
- [ ] Monitor logs

### Phase 4: Verify (Day 5)
- [ ] End-to-end testing
- [ ] Check Agora dashboard
- [ ] Monitor costs
- [ ] Optimize if needed

---

## ✅ Summary

| Aspect | Before | After |
|--------|--------|-------|
| **API Endpoint** | Returns token | Returns token + queues publisher |
| **Components** | API + DB | API + DB + Redis + Publisher |
| **Video Playback** | Local player | Agora live stream |
| **Remote User** | Never joins | Publisher joins as partner |
| **Connection** | Half-used | Fully active |
| **Experience** | Recorded video | Live call |
| **Complexity** | Simple | Moderate |
| **Cost** | $0 | ~$5/month |

---

**Bottom Line:** The backend needs to add a **video publisher service** that joins Agora channels and streams videos as live feeds. The API endpoint gets updated to trigger this service when needed.
