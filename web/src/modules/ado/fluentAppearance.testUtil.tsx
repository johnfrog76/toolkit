/**
 * Fluent's Griffel class names do not say which appearance drew a button, so a
 * test pins it by drawing the reference button and comparing the class lists.
 * Not a test; jest's testMatch ignores it.
 */
import { render } from "@testing-library/react";
import { Button } from "@fluentui/react-components";
import type { ButtonProps } from "@fluentui/react-components";

/** The class list a Fluent Button with these props is drawn with. */
export function buttonClassFor(props: Pick<ButtonProps, "appearance" | "size">): string {
  const { container, unmount } = render(<Button {...props}>x</Button>);
  const cls = container.querySelector("button")!.className;
  unmount();
  return cls;
}
