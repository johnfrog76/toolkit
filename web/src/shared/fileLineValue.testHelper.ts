import { fireEvent, screen } from "@testing-library/react";

/** The address a File line holds: what its tooltip says on keyboard focus, which is what a click copies. */
export async function fileLineValue(): Promise<string> {
  const line = screen.getByTestId("file-path");
  const button = line.querySelector("button");
  if (!button) throw new Error("the File line has no copy button");
  fireEvent.focus(button);
  const tip = await screen.findByRole("tooltip");
  return tip.textContent ?? "";
}

/** The elements come one after another in the document, in this order. */
export function expectInOrder(...elements: Element[]): void {
  for (let i = 0; i < elements.length - 1; i++) {
    const after = elements[i].compareDocumentPosition(elements[i + 1]);
    if (!(after & Node.DOCUMENT_POSITION_FOLLOWING)) {
      throw new Error(`element ${i + 1} is not after element ${i}`);
    }
  }
}

/**
 * The File line sits in the header's meta row, between `lead` (the record's kind)
 * and `rest`, and it is the shared FilePath: one line, one copy button named by its
 * label. Returns the button.
 */
export function fileLineInMeta(lead: Element, rest: Element | null, label: string): HTMLElement {
  const row = screen.getByTestId("detail-meta");
  const lines = screen.getAllByTestId("file-path");
  if (lines.length !== 1) throw new Error(`expected one File line, found ${lines.length}`);
  const line = lines[0];
  if (!row.contains(line) || !row.contains(lead))
    throw new Error("the File line is not in the meta row");
  expectInOrder(...[lead, line, rest].filter((e): e is Element => !!e));
  const button = screen.getByRole("button", { name: label });
  if (!line.contains(button)) throw new Error("the copy button is not the File line's");
  return button;
}
