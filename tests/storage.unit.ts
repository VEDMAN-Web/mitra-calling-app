import assert from "assert";

process.env.R2_PUBLIC_URL = "https://pub-test.r2.dev/";

import { keyFromStorageUrl, isStorageUrl, urlForKey, isPrivateAddress, toAbsoluteMediaUrl } from "../src/common/utils/storage";

// url <-> key round trip
assert.strictEqual(urlForKey("partnerReels/a b.mp4"), "https://pub-test.r2.dev/partnerReels/a%20b.mp4");
assert.strictEqual(keyFromStorageUrl("https://pub-test.r2.dev/partnerReels/a%20b.mp4"), "partnerReels/a b.mp4");
assert.strictEqual(keyFromStorageUrl("https://pub-test.r2.dev/partners/x.jpg?v=1"), "partners/x.jpg");

// anything that is not ours must never be deletable
assert.strictEqual(keyFromStorageUrl("https://res.cloudinary.com/x/image/upload/v1/a.jpg"), null);
assert.strictEqual(keyFromStorageUrl("https://pub-test.r2.dev.evil.com/a.jpg"), null);
assert.strictEqual(keyFromStorageUrl("/uploads/users/a.jpg"), null);
assert.strictEqual(keyFromStorageUrl("https://pub-test.r2.dev/"), null);
assert.strictEqual(isStorageUrl(undefined), false);
assert.strictEqual(isStorageUrl("https://pub-test.r2.dev/users/a.jpg"), true);

// remote-url fetch must refuse internal addresses
for (const bad of ["127.0.0.1", "10.1.2.3", "172.16.0.1", "172.31.255.255", "192.168.1.1", "169.254.169.254", "100.64.0.1", "0.0.0.0", "::1", "fd00::1", "fe80::1", "::ffff:127.0.0.1", "not-an-ip"]) {
  assert.strictEqual(isPrivateAddress(bad), true, bad);
}
for (const good of ["8.8.8.8", "172.32.0.1", "1.1.1.1", "2606:4700:4700::1111"]) {
  assert.strictEqual(isPrivateAddress(good), false, good);
}

process.env.FILE_BASE_URL = "https://api.example.com";
assert.strictEqual(toAbsoluteMediaUrl("/uploads/a.jpg"), "https://api.example.com/uploads/a.jpg");
assert.strictEqual(toAbsoluteMediaUrl("https://pub-test.r2.dev/a.jpg"), "https://pub-test.r2.dev/a.jpg");

console.log("PASS storage.unit");
