import { render } from "@testing-library/react";
import { CodeSpans, splitCodeSpans } from "./CodeSpans";

describe("splitCodeSpans", () => {
  it.each<[string, string, { code: boolean; text: string }[]]>([
    ["no span", "plain words", [{ code: false, text: "plain words" }]],
    [
      "one span in the middle",
      "Check (`az login`), then refresh.",
      [
        { code: false, text: "Check (" },
        { code: true, text: "az login" },
        { code: false, text: "), then refresh." },
      ],
    ],
    [
      "two spans, one at each end",
      "`a` and `b`",
      [
        { code: true, text: "a" },
        { code: false, text: " and " },
        { code: true, text: "b" },
      ],
    ],
    ["a stray backtick stays", "it`s", [{ code: false, text: "it`s" }]],
    ["an empty pair stays", "a `` b", [{ code: false, text: "a `` b" }]],
    ["empty text", "", []],
  ])("%s", (_name, text, parts) => {
    expect(splitCodeSpans(text)).toEqual(parts);
  });
});

describe("CodeSpans", () => {
  it("draws a span as inline code, the backticks gone, the words in order", () => {
    const { container } = render(<CodeSpans text="Check (`az login`), then refresh." />);
    const code = container.querySelectorAll("code");
    expect(code).toHaveLength(1);
    expect(code[0].textContent).toBe("az login");
    expect(container.textContent).toBe("Check (az login), then refresh.");
  });
});
