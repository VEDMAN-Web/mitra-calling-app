import assert from "node:assert/strict";
import { generateKeyPairSync, sign, type KeyObject } from "node:crypto";
import { ticketIsValid } from "../src/common/utils/enterTicket";

const { publicKey, privateKey } = generateKeyPairSync("ed25519");
const key = publicKey.export({ format: "der", type: "spki" }).toString("base64");
const make = (over: object = {}, by: KeyObject = privateKey) => {
  const body = Buffer.from(JSON.stringify({ aud: "crushcall", exp: Date.now() + 60_000, jti: String(Math.random()), ...over })).toString("base64url");
  return `${body}.${sign(null, Buffer.from(body), by).toString("base64url")}`;
};

const good = make();
assert.equal(ticketIsValid(good, "crushcall", key), true, "a new ticket works");
assert.equal(ticketIsValid(good, "crushcall", key), false, "the same ticket works only once");
assert.equal(ticketIsValid(make({ exp: Date.now() - 1 }), "crushcall", key), false, "an old ticket");
assert.equal(ticketIsValid(make({ exp: Date.now() + 86_400_000 }), "crushcall", key), false, "a ticket that lives too long");
assert.equal(ticketIsValid(make({ aud: "teer" }), "crushcall", key), false, "a ticket for another panel");
assert.equal(ticketIsValid(make({}, generateKeyPairSync("ed25519").privateKey), "crushcall", key), false, "a ticket signed by someone else");
assert.equal(ticketIsValid(make().replace(/^./, "f"), "crushcall", key), false, "a changed ticket");
assert.equal(ticketIsValid(make(), "crushcall", ""), false, "off without a key");
for (const bad of [undefined, null, "", ".", "a", "a.b.c", {}, 5, "x".repeat(2000)]) assert.equal(ticketIsValid(bad, "crushcall", key), false);
console.log("enterTicket: ok");
