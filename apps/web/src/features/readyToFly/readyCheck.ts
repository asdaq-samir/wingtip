import { create } from "zustand";

/**
 * What a dry run started now would meet, as Ready to fly's prompt decides
 * it (ReadyToFlyPrompt): "ask", its prompt over the run; "clear", the run
 * at once; null while it cannot yet say (no route, its findings not yet
 * worked out). Set by the prompt from the same rule it opens by, and
 * marked on Dry run (ProfileSideView's data-ready-check), so what follows
 * a start is known before it: the browser specs took the prompt or the
 * own-ship arrow, whichever showed first, and the arrow could come first
 * with the prompt still to open over the run's Play (emergency:44 and
 * dry-run:210 on desktop, run 47283988713).
 */
export const useReadyCheck = create<{ check: "ask" | "clear" | null }>(() => ({ check: null }));
