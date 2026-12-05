/**
 * The shared Rust engine (engine/facade) in the browser: the very rules
 * the planner (wingtip_native) and the phones (the generated `call`) run, asked by name
 * with JSON in and JSON out, so an aviation rule is written once, in
 * Rust, and not again here. The module is engine/bindings/wasm, built by
 * scripts/build/build-engine-wasm.sh into wingtip-engine.wasm beside this file
 * (committed: the web build has no Rust); engine/facade/src/call.rs lists
 * the rules, and engine/contract/engine.schema.json gives each one's
 * input and answer, from which contract.ts beside this file is generated
 * (`npm run types`). So a rule asked by a name the engine has not, with
 * an input not of its shape, or its answer read as another shape, is a
 * type error here rather than a surprise on the phone.
 *
 * main.tsx starts `loadEngine()` and draws at once, so the page's shell
 * paints without waiting for the .wasm; the parts that ask a rule while
 * they render wait behind an engine gate (lib/engine/engineGate) until
 * it is there, and `callEngine` stays synchronous, as the TypeScript
 * rules it replaces were. The tests load it from the file
 * (vitestSetup.ts).
 *
 * The ABI (engine/bindings/wasm/src/lib.rs): wt_alloc(len) -> ptr and
 * wt_free(ptr, len) for the name and the input; wt_call(name_ptr,
 * name_len, input_ptr, input_len) -> ptr, at which a little-endian u32
 * status (0 JSON, 1 an error in words), a u32 length and the bytes;
 * wt_result_free(ptr).
 */
import wasmUrl from "./wingtip-engine.wasm?url";
import type { EngineContract } from "./contract";
import { WEB_RULES, type WebRule } from "./webRules";

/** A rule's name, as call.rs dispatches it. */
type EngineName = keyof EngineContract;
/** What the rule `N` takes. */
export type EngineInput<N extends EngineName> = EngineContract[N]["input"];
/** What the rule `N` answers. */
export type EngineAnswer<N extends EngineName> = EngineContract[N]["answer"];

interface Exports {
  memory: WebAssembly.Memory;
  wt_alloc(len: number): number;
  wt_free(ptr: number, len: number): void;
  wt_call(namePtr: number, nameLen: number, inputPtr: number, inputLen: number): number;
  wt_result_free(ptr: number): void;
}

let engine: Exports | null = null;
let loading: Promise<void> | null = null;
let ready!: () => void;

/** Settles once the engine is loaded (by `loadEngine`). */
export const engineReady: Promise<void> = new Promise((resolve) => {
  ready = resolve;
});

const encoder = new TextEncoder();
const decoder = new TextDecoder();

/** The module compiled from the network, streaming where the server
 *  says application/wasm, else from its bytes: Safari and some servers
 *  (a file:// shell, a CDN with the wrong type) refuse the streaming
 *  compile, and the bytes always work. One fetch: the stream reads a
 *  copy of the answer (clone), the bytes the answer itself, where a
 *  refused stream fetched the 1.2 MB file again. */
async function fromNetwork(url: string): Promise<WebAssembly.Instance> {
  const response = await fetch(url);
  if (typeof WebAssembly.instantiateStreaming === "function") {
    try {
      return (await WebAssembly.instantiateStreaming(response.clone(), {})).instance;
    } catch {
      // Fall through to the bytes of the same answer.
    }
  }
  return (await WebAssembly.instantiate(await response.arrayBuffer(), {})).instance;
}

/**
 * Loads the engine, once: from the app's own built file, or from `bytes`
 * where given (the tests, from the file on disk). Later calls return the
 * first one's promise.
 */
export function loadEngine(bytes?: BufferSource): Promise<void> {
  loading ??= (async () => {
    const instance = bytes ? (await WebAssembly.instantiate(bytes, {})).instance : await fromNetwork(wasmUrl);
    engine = instance.exports as unknown as Exports;
    // Marked settled as React's `use` reads a promise (its status and
    // value), so a part that waits on it (useEngineWhen) reads it at once
    // from now on, rather than suspending a moment to find out.
    Object.assign(engineReady, { status: "fulfilled", value: undefined });
    ready();
  })();
  return loading;
}

/** Whether `callEngine` can answer now. */
export function engineLoaded(): boolean {
  return engine != null;
}

/** The rules the module is built with (webRules.ts, scripts/build/web_rules.py). */
const built: ReadonlySet<string> = new Set(WEB_RULES);

/**
 * The engine's rule `name` worked on `input` (sent as JSON), its answer
 * parsed. Synchronous: it throws where the engine is not loaded yet
 * (a part not behind lib/engine/engineGate), where the rule is not built
 * into the web's module, and where the engine refuses the input, with its
 * words. Only the rules the web asks are built in (`WebRule`, from the
 * web's own callEngine calls): a new one is a type error here until
 * scripts/build/web_rules.py is run and the module rebuilt.
 */
export function callEngine<N extends WebRule>(name: N, input: EngineInput<N>): EngineAnswer<N> {
  return callEngineJson(name, JSON.stringify(input));
}

/**
 * `callEngine` with its input already written as JSON: for a caller that
 * keeps the parts of a large input as text between calls (the airport
 * search's fields, lib/airportIndex), which would otherwise stringify
 * thousands of objects again at each letter.
 */
export function callEngineJson<N extends WebRule>(name: N, json: string): EngineAnswer<N> {
  // A rule the module was built without, asked past the types: said by
  // name and with the fix, not as a vague failure.
  if (!built.has(name))
    throw new Error(
      `The engine rule ${name} is not built into the web's WebAssembly: run scripts/build/web_rules.py and scripts/build/build-engine-wasm.sh.`,
    );
  const e = engine;
  // Asked before it is there: a part drawn outside its engine gate
  // (lib/engine/engineGate). Said plainly, so the stack names the caller.
  if (!e)
    throw new Error(
      `The engine is not loaded yet, so ${name} cannot be worked out: draw the part that asks it inside an EngineGate (lib/engine/engineGate).`,
    );
  const nameAt = written(e, name);
  let inputAt: Written | null = null;
  let out = 0;
  try {
    inputAt = written(e, json);
    out = e.wt_call(nameAt.ptr, nameAt.len, inputAt.ptr, inputAt.len);
    // The memory's buffer is taken afresh after each call into the
    // module: an allocation that grows the memory detaches the old one.
    const head = new DataView(e.memory.buffer, out, 8);
    const status = head.getUint32(0, true),
      len = head.getUint32(4, true);
    const text = decoder.decode(new Uint8Array(e.memory.buffer, out + 8, len));
    if (status !== 0) throw new Error(`The engine's ${name}: ${text}`);
    return JSON.parse(text) as EngineAnswer<N>;
  } finally {
    if (out) e.wt_result_free(out);
    e.wt_free(nameAt.ptr, nameAt.room);
    if (inputAt) e.wt_free(inputAt.ptr, inputAt.room);
  }
}

/** Text written into the module's memory: where, its length in bytes and
 *  the room taken for it (what wt_free is given back). */
interface Written {
  ptr: number;
  len: number;
  room: number;
}

/** `text` as UTF-8 straight into room the module gives (encodeInto), not
 *  encoded into a buffer of its own first and copied across: a route's
 *  input is tens of kilobytes on every call. Room for a byte a UTF-16
 *  unit holds ASCII, the usual JSON; text it does not hold (a name with
 *  an accent) is written again into room for three bytes a unit, the most
 *  UTF-8 takes for one. */
function written(e: Exports, text: string): Written {
  for (const room of [text.length, text.length * 3]) {
    const ptr = e.wt_alloc(room);
    const done = encoder.encodeInto(text, new Uint8Array(e.memory.buffer, ptr, room));
    if (done.read === text.length) return { ptr, len: done.written, room };
    e.wt_free(ptr, room);
  }
  throw new Error("The engine's input could not be written as UTF-8.");
}
