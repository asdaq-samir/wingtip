import type { Page } from "@playwright/test";

/** The page's clock held at noon UTC today, and that instant in seconds, for
 *  what a spec says as "today": a time ten minutes back, read at 00:06 UTC,
 *  was yesterday's (#598's run of 29 Nov 2026). Noon is today in every zone
 *  from UTC-11 to UTC+11. Only the date is held; the page's timers run. */
export async function middayToday(page: Page): Promise<number> {
  const noon = new Date();
  noon.setUTCHours(12, 0, 0, 0);
  await page.clock.setFixedTime(noon);
  return noon.getTime() / 1000;
}
