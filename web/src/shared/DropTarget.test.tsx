import { fireEvent, render, screen } from "@testing-library/react";
import { DropTarget } from "./DropTarget";

// The drop target the Board's lanes and Triage's seats share: one drag type, a
// highlight driven by an enter/leave count so a child never flickers it, a
// refusal when disabled, and onDrop only for its own type.

const TYPE = "application/x-example";
const drag = (types: string[] = [TYPE]) => {
  const dataTransfer = { types, dropEffect: "move", getData: () => "x" };
  return { dataTransfer };
};

function setup(props: Partial<Parameters<typeof DropTarget>[0]> = {}) {
  const onDrop = jest.fn();
  render(
    <DropTarget accepts={TYPE} onDrop={onDrop} aria-label="target" role="group" {...props}>
      <span data-testid="child">child</span>
    </DropTarget>,
  );
  return { onDrop, target: screen.getByRole("group", { name: "target" }) };
}

it("lights under a drag of its type, and moving over a child keeps it lit", () => {
  const { target } = setup();
  const child = screen.getByTestId("child");
  fireEvent.dragEnter(target, drag());
  expect(target.hasAttribute("data-over")).toBe(true);
  fireEvent.dragEnter(child, drag());
  fireEvent.dragLeave(target, drag());
  expect(target.hasAttribute("data-over")).toBe(true);
  fireEvent.dragLeave(child, drag());
  expect(target.hasAttribute("data-over")).toBe(false);
});

it("drops its own type, and nothing else", () => {
  const { target, onDrop } = setup();
  fireEvent.dragEnter(target, drag(["text/plain"]));
  expect(target.hasAttribute("data-over")).toBe(false);
  fireEvent.drop(target, drag(["text/plain"]));
  expect(onDrop).not.toHaveBeenCalled();
  fireEvent.dragEnter(target, drag());
  fireEvent.drop(target, drag());
  expect(onDrop).toHaveBeenCalledTimes(1);
  expect(target.hasAttribute("data-over")).toBe(false);
});

it("disabled, it refuses: no highlight, dropEffect none, no drop", () => {
  const { target, onDrop } = setup({ disabled: true });
  const over = drag();
  fireEvent.dragEnter(target, over);
  fireEvent.dragOver(target, over);
  expect(over.dataTransfer.dropEffect).toBe("none");
  expect(target.hasAttribute("data-over")).toBe(false);
  fireEvent.drop(target, over);
  expect(onDrop).not.toHaveBeenCalled();
});

it("a drag that ends elsewhere puts the highlight out", () => {
  const { target } = setup();
  fireEvent.dragEnter(target, drag());
  expect(target.hasAttribute("data-over")).toBe(true);
  fireEvent(window, new Event("dragend"));
  expect(target.hasAttribute("data-over")).toBe(false);
});
