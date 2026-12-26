import { BRIDGE } from "../shell/consts";
import { isStatedRefusal, noticeFor, unreachableNotice } from "./refusal";

// What the command reported tells a stated refusal from a failure: the bridge's
// refusal exit code and nothing else.
describe("isStatedRefusal", () => {
  const rows: [string, { status: string; exit_code: number }, boolean][] = [
    ["a verb's stated refusal", { status: "error", exit_code: BRIDGE.refusalExitCode }, true],
    ["a function that threw", { status: "error", exit_code: 1 }, false],
    ["a failed pre-flight", { status: "error", exit_code: 2 }, false],
    ["no such function", { status: "error", exit_code: 127 }, false],
    ["the agent could not start the host", { status: "error", exit_code: -1 }, false],
    [
      "a request the bridge rejected",
      { status: "rejected", exit_code: BRIDGE.refusalExitCode },
      false,
    ],
    ["a timeout", { status: "timeout", exit_code: -1 }, false],
    ["a success", { status: "success", exit_code: 0 }, false],
  ];
  it.each(rows)("%s", (_name, result, expected) => {
    expect(isStatedRefusal(result)).toBe(expected);
    expect(noticeFor(result, "x")).toEqual({ text: "x", refused: expected });
  });

  it("an unreachable agent is a failure", () => {
    expect(unreachableNotice("down").refused).toBe(false);
  });
});
