/* A `har` spec's POST as its HARs key it (e2e/har.ts; docs/CI.md, "HAR
 * specs"), beside har.ts for its size. */

/** A JSON object's fields, or nothing for a body that is not one (a file sent). */
function fieldsOf(body: string): Record<string, unknown> | undefined {
  try {
    const json: unknown = JSON.parse(body);
    return json && typeof json === "object" && !Array.isArray(json) ? (json as Record<string, unknown>) : undefined;
  } catch {
    return undefined;
  }
}

/**
 * A POST's body as its HARs key it, `url` as they do (asRecorded): as sent
 * where one holds it; else, for a JSON body, the recorded one to the same
 * URL with the most fields the same. What the page posts as answers fall
 * (the NOTAMs ranked by the nav log's time and the runways picked by the
 * winds) differs with how fast the stack answered, which the replay's does
 * at once.
 */
export function postedAs(url: string, body: string | null, posts: { url: string; body: string }[]) {
  const asked = body === null ? undefined : fieldsOf(body);
  if (!asked || posts.some((p) => p.url === url && p.body === body)) return body;
  const alike = (recorded: string) => {
    const fields = fieldsOf(recorded);
    return fields ? Object.keys(asked).filter((k) => JSON.stringify(asked[k]) === JSON.stringify(fields[k])).length : -1;
  };
  // The first most alike: this test's own on a tie.
  let top: { url: string; body: string } | undefined;
  for (const p of posts) if (p.url === url && (!top || alike(p.body) > alike(top.body))) top = p;
  return top?.body ?? body;
}
