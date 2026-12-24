import assert from "assert";
import { Types } from "mongoose";
import { CallLog } from "../src/models/CallLog";
import { User } from "../src/models/User";
import { FREE_CALLS_LIMIT, FREE_FIRST_CALL_SECONDS, registerCallJoin } from "../src/shared/services/call.service";
import { isPlaceholderReel, realPreviewUrl } from "../src/common/utils/placeholderMedia";

// One user in memory; only the calls registerCallJoin makes for a free call are stubbed.
const user = { _id: new Types.ObjectId(), freeCallAvailable: true, freeCallsUsed: 0 };
const query = (value: unknown) => ({ select: async () => value });

const callLog = CallLog as unknown as Record<string, unknown>;
callLog.findOne = () => query({ callerId: user._id, partnerId: new Types.ObjectId(), isCloudVideo: true });
callLog.updateOne = async () => ({});

const users = User as unknown as Record<string, unknown>;
users.findOneAndUpdate = (filter: { freeCallAvailable: boolean }, update: { $inc: { freeCallsUsed: number } }) => {
  if (!filter.freeCallAvailable || !user.freeCallAvailable) return query(null);
  user.freeCallsUsed += update.$inc.freeCallsUsed;
  return query({ ...user });
};
users.updateOne = async (_: unknown, update: { $set: { freeCallAvailable: boolean } }) => {
  user.freeCallAvailable = update.$set.freeCallAvailable;
};
// A paid call looks the user up to bill them: reaching this means the call was not free.
let billed = 0;
users.findById = async () => {
  billed++;
  return null;
};

const events: { name: string; data: { freeCallSeconds: number } }[] = [];
const io = { to: () => ({ emit: (name: string, data: { freeCallSeconds: number }) => events.push({ name, data }) }) };

async function connect(): Promise<void> {
  const callId = String(new Types.ObjectId());
  await registerCallJoin(io as never, callId, "user");
  await registerCallJoin(io as never, callId, "partner");
}

async function main() {
  assert.strictEqual(FREE_CALLS_LIMIT, 3);
  for (let n = 1; n <= FREE_CALLS_LIMIT; n++) {
    assert.strictEqual(user.freeCallAvailable, true, `free call ${n} is available`);
    await connect();
    assert.strictEqual(user.freeCallsUsed, n);
    assert.strictEqual(events.length, n);
    assert.deepStrictEqual(
      [events[n - 1].name, events[n - 1].data.freeCallSeconds],
      ["call:free_trial_started", FREE_FIRST_CALL_SECONDS]
    );
  }
  assert.strictEqual(user.freeCallAvailable, false, "the third one was the last");
  assert.strictEqual(billed, 0);

  await connect().catch(() => undefined);
  assert.strictEqual(events.length, FREE_CALLS_LIMIT, "the fourth call is not free");
  assert.strictEqual(user.freeCallsUsed, FREE_CALLS_LIMIT);

  // Seeded test media is never sent to users; real uploads are.
  const r2 = "https://pub-test.r2.dev";
  assert.strictEqual(isPlaceholderReel(`${r2}/partnerReels/dummy-reel-6b051720a391c23dc96bfa1e-1.mp4`), true);
  assert.strictEqual(isPlaceholderReel(`${r2}/partnerReels/1796992228480-887575975.mp4`), false);
  assert.strictEqual(realPreviewUrl(`${r2}/partnerPreviewClips/6b051720a391c23dc96bfa26-preview.mp4`), undefined);
  for (const name of ["1796979867332-564113313.mp4", "siyaaaa-1797483558536-preview.mp4", "csv-1796984815686-2-558177938-preview.mp4"]) {
    assert.strictEqual(realPreviewUrl(`${r2}/partnerPreviewClips/${name}`), `${r2}/partnerPreviewClips/${name}`);
  }
  assert.strictEqual(realPreviewUrl(undefined), undefined);

  console.log("PASS freeCalls.unit");
  process.exit(0); // free-call timers are still running
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
