import { BRIDGE } from "../shell/consts";

/**
 * What a confirmation dialog shows under its question when the act did not
 * happen. `refused` is true for a refusal the verb STATED -- a sentence that
 * tells you what to fix or wait for -- and false for a failure: the agent not
 * answering, or a command that failed without saying why. The dialog draws the
 * first plainly and the second in the error colour.
 */
export interface ConfirmNotice {
  text: string;
  refused: boolean;
}

/** The shape of a bridge answer this rule reads: `CommandResponse` has it. */
interface BridgeAnswer {
  status: string;
  exit_code: number;
}

/**
 * Did the verb state a refusal? The bridge answers a stated refusal with
 * `bridge.refusalExitCode` (consts.json), and every other non-zero exit -- a
 * function that threw, a failed pre-flight -- with its own code, so the exit
 * code is the whole difference; a status other than `error` (rejected, timeout)
 * never is one.
 */
export function isStatedRefusal(result: BridgeAnswer): boolean {
  return result.status === "error" && result.exit_code === BRIDGE.refusalExitCode;
}

/** A refusal or failure notice from a bridge answer and the text drawn for it. */
export function noticeFor(result: BridgeAnswer, text: string): ConfirmNotice {
  return { text, refused: isStatedRefusal(result) };
}

/** An agent that did not answer: a failure, drawn as one. */
export function unreachableNotice(text: string): ConfirmNotice {
  return { text, refused: false };
}
