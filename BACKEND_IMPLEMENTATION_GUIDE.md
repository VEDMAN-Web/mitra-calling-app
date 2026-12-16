# Backend Implementation Guide: Agora Video Publisher for Fake Partners

## Overview

This guide explains the backend changes needed to support fake partner video calls through Agora. The backend must run a **video publisher service** that joins Agora channels and streams recorded videos as live feeds.

## Architecture Components

```
┌─────────────────────┐
│   Flutter Client    │
│  (Already Done ✅)  │
└──────────┬──────────┘
           │
           │ 1. POST /api/calls/agora-token { partnerId }
           ↓
┌─────────────────────┐
│   API Server        │
│  (Needs Updates)    │
└──────────┬──────────┘
           │
           │ 2. Trigger Video Publisher
           ↓
┌─────────────────────┐
│  Video Publisher    │
│  Service (New)      │
└──────────┬──────────┘
           │
           │ 3. Join Agora + Stream Video
           ↓
┌─────────────────────┐
│   Agora Channel     │
│  (Both Connected)   │
└─────────────────────┘
```

## Required Changes

### 1. Video Publisher Service (New Component)

This is a **standalone service** that:
- Listens for video call requests
- Joins Agora channels as the partner
- Streams recorded videos as live feeds
- Manages multiple concurrent calls

### 2. API Endpoint Updates

Update existing endpoint to trigger video publisher:
- `POST /api/calls/agora-token`

### 3. Database/Queue System

Track active video calls and pass info to publisher:
- Channel name
- Partner ID
- Video URL
- Timestamp

---

## Implementation Options

### Option A: Node.js Video Publisher (Recommended)

**Pros:** JavaScript, good Agora SDK support, easier integration  
**Cons:** Resource intensive for video encoding  

### Option B: Python Video Publisher

**Pros:** Great for video processing (FFmpeg), ML capabilities  
**Cons:** Agora Python SDK is less mature  

### Option C: Go Video Publisher

**Pros:** High performance, low resource usage  
**Cons:** Smaller ecosystem, more complex setup  

**Recommendation:** Start with **Node.js** for faster development, migrate to Go later if performance is critical.

---

## Detailed Implementation

## Part 1: Video Publisher Service (Node.js)

### A. Setup & Dependencies

```bash
mkdir agora-video-publisher
cd agora-video-publisher
npm init -y
npm install agora-rtc-sdk-ng ffmpeg-static fluent-ffmpeg bull redis ioredis
```

**Dependencies:**
- `agora-rtc-sdk-ng` - Agora Web SDK (or use `agora_node_ext` for native)
- `ffmpeg-static` - Video processing
- `fluent-ffmpeg` - FFmpeg wrapper
- `bull` - Job queue (Redis-based)
- `redis` / `ioredis` - Queue backend

### B. Core Publisher Service

```javascript
// publisher.js
const AgoraRTC = require('agora-rtc-sdk-ng');
const ffmpeg = require('fluent-ffmpeg');
const ffmpegPath = require('ffmpeg-static');
const { EventEmitter } = require('events');

ffmpeg.setFfmpegPath(ffmpegPath);

class VideoPublisher extends EventEmitter {
  constructor(config) {
    super();
    this.appId = config.agoraAppId;
    this.appCertificate = config.agoraCertificate;
    this.activePublishers = new Map(); // channelId -> publisher
  }

  /**
   * Derives Agora UID from partner ID (must match client-side!)
   * Client uses: last 8 hex digits of MongoDB ID
   */
  uidFromPartnerId(partnerId) {
    const tail = partnerId.length > 8 
      ? partnerId.slice(-8) 
      : partnerId;
    return parseInt(tail, 16);
  }

  /**
   * Generates Agora token for video publisher
   */
  generateToken(channelName, uid, role = 'publisher') {
    const { RtcTokenBuilder, RtcRole } = require('agora-access-token');
    
    const privilegeExpiredTs = Math.floor(Date.now() / 1000) + 3600; // 1 hour
    const roleType = role === 'publisher' 
      ? RtcRole.PUBLISHER 
      : RtcRole.SUBSCRIBER;

    return RtcTokenBuilder.buildTokenWithUid(
      this.appId,
      this.appCertificate,
      channelName,
      uid,
      roleType,
      privilegeExpiredTs
    );
  }

  /**
   * Publishes a video to an Agora channel
   */
  async publishVideo(options) {
    const { 
      channelName, 
      partnerId, 
      videoUrl, 
      userId // The client user's ID (for logging)
    } = options;

    const publisherId = `${channelName}_${partnerId}`;
    
    // Check if already publishing
    if (this.activePublishers.has(publisherId)) {
      console.log(`[Publisher] Already active: ${publisherId}`);
      return;
    }

    console.log(`[Publisher] Starting: channel=${channelName}, partner=${partnerId}`);

    try {
      const uid = this.uidFromPartnerId(partnerId);
      const token = this.generateToken(channelName, uid, 'publisher');

      // Create Agora client
      const client = AgoraRTC.createClient({ 
        mode: 'live', 
        codec: 'vp8' 
      });

      // Set client role to host (publisher)
      await client.setClientRole('host');

      // Join channel
      await client.join(this.appId, channelName, token, uid);
      console.log(`[Publisher] Joined channel: ${channelName} with uid=${uid}`);

      // Create video track from recorded video
      const videoTrack = await this.createVideoTrackFromUrl(videoUrl);
      
      // Store publisher info
      this.activePublishers.set(publisherId, {
        client,
        videoTrack,
        channelName,
        partnerId,
        uid,
        startTime: Date.now()
      });

      // Publish video track to channel
      await client.publish([videoTrack]);
      console.log(`[Publisher] Published video track to channel: ${channelName}`);

      this.emit('published', { channelName, partnerId, uid });

      // Monitor video end
      videoTrack.on('track-ended', async () => {
        console.log(`[Publisher] Video ended: ${channelName}`);
        await this.stopPublishing(channelName, partnerId);
      });

      // Set timeout for maximum call duration (e.g., 5 minutes)
      setTimeout(async () => {
        if (this.activePublishers.has(publisherId)) {
          console.log(`[Publisher] Timeout reached: ${channelName}`);
          await this.stopPublishing(channelName, partnerId);
        }
      }, 5 * 60 * 1000); // 5 minutes

    } catch (error) {
      console.error(`[Publisher] Error publishing video:`, error);
      await this.stopPublishing(channelName, partnerId);
      throw error;
    }
  }

  /**
   * Creates an Agora video track from a video URL
   * Uses FFmpeg to process and stream the video
   */
  async createVideoTrackFromUrl(videoUrl) {
    // For web-based Agora SDK, we need to convert video to MediaStream
    // This is complex - better to use Agora's native SDK for this
    
    // Option 1: Use Canvas + Video element (browser environment)
    // Option 2: Use FFmpeg to create RTMP stream, then consume in Agora
    // Option 3: Use Agora's native Node SDK with custom video source
    
    // This is a simplified placeholder - see detailed implementation below
    const videoElement = await this.loadVideoElement(videoUrl);
    const stream = videoElement.captureStream(30); // 30 fps
    const videoTrack = stream.getVideoTracks()[0];
    
    return AgoraRTC.createCustomVideoTrack({
      mediaStreamTrack: videoTrack
    });
  }

  /**
   * Stops publishing to a channel
   */
  async stopPublishing(channelName, partnerId) {
    const publisherId = `${channelName}_${partnerId}`;
    const publisher = this.activePublishers.get(publisherId);

    if (!publisher) {
      return;
    }

    console.log(`[Publisher] Stopping: ${channelName}`);

    try {
      // Unpublish tracks
      if (publisher.videoTrack) {
        await publisher.client.unpublish([publisher.videoTrack]);
        publisher.videoTrack.close();
      }

      // Leave channel
      await publisher.client.leave();
      
      this.activePublishers.delete(publisherId);
      
      this.emit('stopped', { channelName, partnerId });
      
      console.log(`[Publisher] Stopped: ${channelName}`);
    } catch (error) {
      console.error(`[Publisher] Error stopping publisher:`, error);
    }
  }

  /**
   * Stop all active publishers (cleanup)
   */
  async stopAll() {
    const promises = [];
    for (const [publisherId, publisher] of this.activePublishers.entries()) {
      promises.push(
        this.stopPublishing(publisher.channelName, publisher.partnerId)
      );
    }
    await Promise.all(promises);
  }
}

module.exports = VideoPublisher;
```

### C. Queue Worker

```javascript
// worker.js
const Queue = require('bull');
const VideoPublisher = require('./publisher');

// Initialize video publisher
const publisher = new VideoPublisher({
  agoraAppId: process.env.AGORA_APP_ID,
  agoraCertificate: process.env.AGORA_APP_CERTIFICATE
});

// Create job queue
const videoCallQueue = new Queue('video-calls', {
  redis: {
    host: process.env.REDIS_HOST || 'localhost',
    port: process.env.REDIS_PORT || 6379
  }
});

// Process video call jobs
videoCallQueue.process(async (job) => {
  const { channelName, partnerId, videoUrl, userId } = job.data;
  
  console.log(`[Worker] Processing job: ${job.id}`, {
    channelName,
    partnerId,
    userId
  });

  try {
    await publisher.publishVideo({
      channelName,
      partnerId,
      videoUrl,
      userId
    });
    
    return { success: true, channelName, partnerId };
  } catch (error) {
    console.error(`[Worker] Job failed:`, error);
    throw error;
  }
});

// Handle graceful shutdown
process.on('SIGTERM', async () => {
  console.log('[Worker] Shutting down...');
  await publisher.stopAll();
  await videoCallQueue.close();
  process.exit(0);
});

console.log('[Worker] Video publisher worker started');
```

### D. Configuration

```javascript
// config.js
module.exports = {
  agora: {
    appId: process.env.AGORA_APP_ID,
    appCertificate: process.env.AGORA_APP_CERTIFICATE
  },
  redis: {
    host: process.env.REDIS_HOST || 'localhost',
    port: process.env.REDIS_PORT || 6379
  },
  video: {
    maxDuration: 5 * 60 * 1000, // 5 minutes
    defaultFps: 30,
    defaultBitrate: 800 // kbps
  }
};
```

---

## Part 2: API Server Updates

### A. Update Token Endpoint

```javascript
// routes/calls.js (Node.js/Express example)
const express = require('express');
const router = express.Router();
const Queue = require('bull');
const { RtcTokenBuilder, RtcRole } = require('agora-access-token');

const videoCallQueue = new Queue('video-calls', {
  redis: {
    host: process.env.REDIS_HOST,
    port: process.env.REDIS_PORT
  }
});

/**
 * POST /api/calls/agora-token
 * Returns Agora token for video call and triggers video publisher
 */
router.post('/agora-token', async (req, res) => {
  try {
    const { partnerId } = req.body;
    const userId = req.user.id; // From auth middleware

    // Generate unique channel name
    const channelName = `call_${Date.now()}_${generateId()}`;

    // Derive client's UID
    const clientUid = uidFromUserId(userId);

    // Generate token for client
    const token = generateAgoraToken(channelName, clientUid, 'publisher');

    // Check if partner is "fake" (needs video publisher)
    const partner = await Partner.findById(partnerId);
    const isFakePartner = partner.isFake || (partner.isReal && partner.isOnCall);

    if (isFakePartner) {
      // Get fallback video URL
      const videoUrl = await getPartnerFallbackVideo(partnerId);

      if (videoUrl) {
        // Queue video publisher job (async, don't wait)
        await videoCallQueue.add({
          channelName,
          partnerId,
          videoUrl,
          userId,
          timestamp: Date.now()
        }, {
          attempts: 3,
          backoff: {
            type: 'exponential',
            delay: 2000
          },
          timeout: 30000 // 30 seconds
        });

        console.log(`[API] Queued video publisher: channel=${channelName}, partner=${partnerId}`);
      }
    }

    // Return token to client
    res.json({
      channel: channelName,
      token: token,
      uid: clientUid // Optional: client can derive this too
    });

  } catch (error) {
    console.error('[API] Error generating Agora token:', error);
    res.status(500).json({ error: 'Failed to generate token' });
  }
});

/**
 * Helper: Generate Agora token
 */
function generateAgoraToken(channelName, uid, role = 'publisher') {
  const appId = process.env.AGORA_APP_ID;
  const appCertificate = process.env.AGORA_APP_CERTIFICATE;
  const privilegeExpiredTs = Math.floor(Date.now() / 1000) + 3600; // 1 hour
  
  const roleType = role === 'publisher' 
    ? RtcRole.PUBLISHER 
    : RtcRole.SUBSCRIBER;

  return RtcTokenBuilder.buildTokenWithUid(
    appId,
    appCertificate,
    channelName,
    uid,
    roleType,
    privilegeExpiredTs
  );
}

/**
 * Helper: Derive UID from user ID (must match client!)
 */
function uidFromUserId(userId) {
  const tail = userId.length > 8 ? userId.slice(-8) : userId;
  return parseInt(tail, 16);
}

/**
 * Helper: Get partner's fallback video URL
 */
async function getPartnerFallbackVideo(partnerId) {
  // Query your database for partner's video
  const partner = await Partner.findById(partnerId);
  return partner?.fallbackVideoUrl || partner?.videos?.[0]?.url;
}

function generateId() {
  return Math.random().toString(36).substring(2, 15);
}

module.exports = router;
```

### B. Database Schema Updates

```javascript
// models/VideoCall.js (MongoDB/Mongoose example)
const mongoose = require('mongoose');

const videoCallSchema = new mongoose.Schema({
  channelName: { type: String, required: true, unique: true },
  userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  partnerId: { type: mongoose.Schema.Types.ObjectId, ref: 'Partner', required: true },
  
  // Video publisher details
  publisherActive: { type: Boolean, default: false },
  publisherUid: { type: Number },
  videoUrl: { type: String },
  
  // Call metadata
  startedAt: { type: Date, default: Date.now },
  endedAt: { type: Date },
  duration: { type: Number }, // seconds
  
  // Status
  status: { 
    type: String, 
    enum: ['pending', 'active', 'completed', 'failed'],
    default: 'pending'
  }
});

module.exports = mongoose.model('VideoCall', videoCallSchema);
```

---

## Part 3: Alternative: Python Implementation

If you prefer Python (better for video processing):

### A. Python Video Publisher

```python
# publisher.py
import asyncio
import logging
from agora.rtc.rtc_connection import RTCConnection
from agora.rtc.video_frame import VideoFrame
import cv2
import numpy as np

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

class VideoPublisher:
    def __init__(self, app_id, app_certificate):
        self.app_id = app_id
        self.app_certificate = app_certificate
        self.active_publishers = {}

    def uid_from_partner_id(self, partner_id: str) -> int:
        """Derive UID from partner ID (must match client!)"""
        tail = partner_id[-8:] if len(partner_id) > 8 else partner_id
        return int(tail, 16)

    async def publish_video(self, channel_name, partner_id, video_url, user_id):
        """Publish video to Agora channel"""
        uid = self.uid_from_partner_id(partner_id)
        
        logger.info(f"Publishing to channel={channel_name}, uid={uid}")

        # Create RTC connection
        connection = RTCConnection()
        
        # Join channel
        await connection.connect(
            app_id=self.app_id,
            channel_name=channel_name,
            token=self.generate_token(channel_name, uid),
            uid=uid
        )

        # Stream video frames
        await self.stream_video_frames(connection, video_url)

        # Cleanup
        await connection.disconnect()

    async def stream_video_frames(self, connection, video_url):
        """Read video and push frames to Agora"""
        cap = cv2.VideoCapture(video_url)
        fps = int(cap.get(cv2.CAP_PROP_FPS))
        frame_delay = 1.0 / fps

        while cap.isOpened():
            ret, frame = cap.read()
            if not ret:
                break

            # Convert to Agora video frame
            video_frame = VideoFrame(
                buffer=frame.tobytes(),
                width=frame.shape[1],
                height=frame.shape[0],
                type=VideoFrame.Type.RGBA
            )

            # Push frame to Agora
            await connection.push_video_frame(video_frame)

            # Maintain FPS
            await asyncio.sleep(frame_delay)

        cap.release()
        logger.info(f"Video stream completed")

    def generate_token(self, channel_name, uid):
        """Generate Agora token"""
        from agora_token_builder import RtcTokenBuilder, Role_Publisher
        
        privilege_expired_ts = int(time.time()) + 3600
        return RtcTokenBuilder.buildTokenWithUid(
            self.app_id,
            self.app_certificate,
            channel_name,
            uid,
            Role_Publisher,
            privilege_expired_ts
        )
```

### B. Python Worker

```python
# worker.py
from celery import Celery
from publisher import VideoPublisher
import os

app = Celery('video_publisher', broker=os.getenv('REDIS_URL'))

publisher = VideoPublisher(
    app_id=os.getenv('AGORA_APP_ID'),
    app_certificate=os.getenv('AGORA_APP_CERTIFICATE')
)

@app.task
def publish_video_task(channel_name, partner_id, video_url, user_id):
    """Celery task to publish video"""
    asyncio.run(
        publisher.publish_video(channel_name, partner_id, video_url, user_id)
    )
```

---

## Part 4: Deployment

### A. Docker Compose Setup

```yaml
# docker-compose.yml
version: '3.8'

services:
  redis:
    image: redis:7-alpine
    ports:
      - "6379:6379"
    volumes:
      - redis_data:/data

  video-publisher:
    build: ./video-publisher
    environment:
      - AGORA_APP_ID=${AGORA_APP_ID}
      - AGORA_APP_CERTIFICATE=${AGORA_APP_CERTIFICATE}
      - REDIS_HOST=redis
      - REDIS_PORT=6379
      - NODE_ENV=production
    depends_on:
      - redis
    restart: unless-stopped
    deploy:
      replicas: 2  # Scale as needed

  api-server:
    build: ./api-server
    ports:
      - "3000:3000"
    environment:
      - AGORA_APP_ID=${AGORA_APP_ID}
      - AGORA_APP_CERTIFICATE=${AGORA_APP_CERTIFICATE}
      - REDIS_HOST=redis
      - DATABASE_URL=${DATABASE_URL}
    depends_on:
      - redis
    restart: unless-stopped

volumes:
  redis_data:
```

### B. Environment Variables

```bash
# .env
AGORA_APP_ID=your_agora_app_id
AGORA_APP_CERTIFICATE=your_agora_certificate
REDIS_HOST=localhost
REDIS_PORT=6379
DATABASE_URL=mongodb://localhost:27017/yourdb
```

---

## Part 5: Testing

### A. Test Script

```javascript
// test-publisher.js
const VideoPublisher = require('./publisher');

async function test() {
  const publisher = new VideoPublisher({
    agoraAppId: process.env.AGORA_APP_ID,
    agoraCertificate: process.env.AGORA_APP_CERTIFICATE
  });

  try {
    await publisher.publishVideo({
      channelName: 'test_channel_123',
      partnerId: '6b0e9809f4645b4a7d3ae166',
      videoUrl: 'https://example.com/video.mp4',
      userId: 'test_user_123'
    });

    console.log('✅ Video published successfully');
  } catch (error) {
    console.error('❌ Test failed:', error);
  }
}

test();
```

---

## Part 6: Monitoring & Logging

### A. Logging Best Practices

```javascript
const winston = require('winston');

const logger = winston.createLogger({
  level: 'info',
  format: winston.format.json(),
  transports: [
    new winston.transports.File({ filename: 'error.log', level: 'error' }),
    new winston.transports.File({ filename: 'combined.log' }),
    new winston.transports.Console({
      format: winston.format.simple()
    })
  ]
});

// Log key events
logger.info('Publisher started', { channelName, partnerId, uid });
logger.info('Video published', { channelName, duration });
logger.error('Publisher error', { error: error.message, stack: error.stack });
```

### B. Metrics to Track

- Active publishers count
- Video publish success rate
- Average connection time
- Failed publishes (with reasons)
- Agora API usage
- Queue length and processing time

---

## Security Considerations

1. **Token Generation**
   - Always use server-side token generation
   - Set appropriate expiration times (1 hour recommended)
   - Use PUBLISHER role for video publisher
   - Use AUDIENCE role for viewers (if any)

2. **Video URL Validation**
   - Validate video URLs before streaming
   - Check file size limits
   - Sanitize partner IDs
   - Rate limit token requests

3. **Resource Management**
   - Limit concurrent publishers
   - Set maximum video duration
   - Clean up stale connections
   - Monitor memory usage

4. **Error Handling**
   - Retry failed publishes (with backoff)
   - Log all errors with context
   - Alert on repeated failures
   - Graceful degradation (fallback to client-side player)

---

## Performance Optimization

1. **Video Processing**
   - Pre-transcode videos to optimal format
   - Cache processed videos
   - Use CDN for video storage
   - Compress videos appropriately

2. **Scaling**
   - Use Redis for queue management
   - Deploy multiple worker instances
   - Load balance across publishers
   - Auto-scale based on demand

3. **Resource Usage**
   - Monitor CPU/memory per publisher
   - Limit concurrent streams per server
   - Use efficient video codecs (VP8/H.264)
   - Optimize frame rate and bitrate

---

## Cost Estimation

Agora charges based on:
- **Video minutes**: $0.99 per 1,000 minutes (SD)
- **Audio minutes**: $0.99 per 1,000 minutes

Example: 100 fake partner calls/day × 2 minutes average = 200 minutes/day
- Monthly cost: 200 × 30 = 6,000 minutes = ~$6/month

**Optimization tips:**
- Use lower resolution for fake calls
- Implement call duration limits
- Monitor usage in Agora dashboard
- Set up billing alerts

---

## Summary Checklist

Backend implementation needs:

- [ ] Video publisher service (Node.js or Python)
- [ ] Job queue system (Redis + Bull/Celery)
- [ ] Update `/api/calls/agora-token` endpoint
- [ ] UID derivation matching client-side
- [ ] Token generation for publisher
- [ ] Video streaming logic
- [ ] Database schema for tracking calls
- [ ] Docker deployment setup
- [ ] Monitoring and logging
- [ ] Error handling and retries
- [ ] Security measures
- [ ] Testing and validation

---

## Next Steps

1. **Choose implementation** (Node.js recommended)
2. **Set up Redis** for job queue
3. **Implement video publisher** service
4. **Update API endpoint** to trigger publisher
5. **Test end-to-end** with Flutter client
6. **Deploy to staging** environment
7. **Monitor Agora usage** and costs
8. **Optimize and scale** as needed

## Support Resources

- **Agora Docs**: https://docs.agora.io/en/video-calling/overview/product-overview
- **Agora Token Builder**: https://github.com/AgoraIO/Tools/tree/master/DynamicKey/AgoraDynamicKey
- **FFmpeg Guide**: https://ffmpeg.org/documentation.html
- **Bull Queue**: https://github.com/OptimalBits/bull

---

Need help with implementation? Contact your backend team with this guide!
