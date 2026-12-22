// Unit checks for the admin app-links validation and the built-in defaults. Run with: npx tsx tests/appLinks.unit.ts
import assert from "assert";
import { parseAppLinksPatch } from "../src/common/utils/appLinks";
import { DEFAULT_APP_LINKS } from "../src/config/appLinks";
import { HttpError } from "../src/common/utils/HttpError";

function rejects(body: unknown, message: string, label: string) {
  assert.throws(
    () => parseAppLinksPatch(body),
    (err: unknown) => err instanceof HttpError && err.status === 400 && err.message.includes(message),
    label
  );
  console.log(`PASS ${label}`);
}

const ok = parseAppLinksPatch({ partner: { termsUrl: "  https://example.com/terms.html  " }, user: { helpUrl: "https://example.com/help" } });
assert.deepStrictEqual(ok, { partner: { termsUrl: "https://example.com/terms.html" }, user: { helpUrl: "https://example.com/help" } });
console.log("PASS valid partial update is trimmed and only sent fields are returned");

rejects(null, "object", "null body rejected");
rejects([], "object", "array body rejected");
rejects({}, "at least one", "empty body rejected");
rejects({ user: {} }, "at least one", "empty app object rejected");
rejects({ admin: { termsUrl: "https://a.com" } }, "Unknown app", "unknown app rejected");
rejects({ user: { termsUrls: "https://a.com" } }, "Unknown field", "typo in field name rejected");
rejects({ user: "https://a.com" }, "must be an object", "app value that is not an object rejected");
rejects({ user: { termsUrl: "http://a.com/t" } }, "https", "http link rejected");
rejects({ user: { termsUrl: "javascript:alert(1)" } }, "https", "javascript: link rejected");
rejects({ user: { termsUrl: "not a url" } }, "valid URL", "garbage rejected");
rejects({ user: { termsUrl: "   " } }, "non-empty", "blank rejected");
rejects({ user: { termsUrl: 5 } }, "non-empty", "non-string rejected");
rejects({ user: { termsUrl: "https://a.com/" + "x".repeat(2100) } }, "too long", "very long URL rejected");

for (const app of ["user", "partner"] as const) {
  for (const url of Object.values(DEFAULT_APP_LINKS[app])) {
    assert.ok(url.startsWith("https://"), `${app} default ${url} is https`);
  }
}
console.log("PASS all 6 default links are https");
