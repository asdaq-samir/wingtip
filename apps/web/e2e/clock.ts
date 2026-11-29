import type { Page } from "@playwright/test";
import { NOON } from "./test";

/** NOON in seconds, the day every spec now opens on (test.ts): kept only
 *  for plane-card.spec, whose branch is in flight beside the calm wave's;
 *  the merge moves it onto NOON and deletes this file. */
export async function middayToday(_page: Page): Promise<number> {
  return NOON.getTime() / 1000;
}
