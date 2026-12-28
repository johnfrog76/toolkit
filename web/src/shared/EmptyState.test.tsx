import { render, screen } from "@testing-library/react";
import { rulesOf } from "../shell/kinds/panelShapeAssert";
import { renderToStaticMarkup } from "react-dom/server";
import {
  CloudOffRegular,
  DocumentTextRegular,
  ErrorCircleRegular,
  FilterDismissRegular,
} from "@fluentui/react-icons";
import { EmptyState } from "./EmptyState";

describe("EmptyState", () => {
  // Fluent's Text aligns itself to the start, so a title that wraps to two lines
  // would hang from the left under a centred icon unless the title centres itself.
  it("centres its title, so a wrapped title reads centred like a one-line one", () => {
    render(<EmptyState icon={<DocumentTextRegular />} title="No cards in Waiting on review" />);
    expect(getComputedStyle(screen.getByText("No cards in Waiting on review")).textAlign).toBe(
      "center",
    );
  });

  it("centres its detail too", () => {
    render(<EmptyState icon={<DocumentTextRegular />} title="Empty" detail="A longer reason" />);
    expect(getComputedStyle(screen.getByText("A longer reason")).textAlign).toBe("center");
  });

  // The tone is the one place the colour is chosen. A read that failed is not an
  // emergency -- nothing was lost, and the next read will most likely work -- so
  // only a failed write, a refused act or lost data is red. A failed read is
  // announced too: politely where the tracker answered nothing.
  const RED = /colorPaletteRedForeground1/;
  // An icon is known by its drawing: the svg's paths, whatever classes it carries.
  const paths = (html: string) => Array.from(html.matchAll(/ d="([^"]+)"/g), (m) => m[1]).join();
  const ICONS = {
    own: paths(renderToStaticMarkup(<DocumentTextRegular />)),
    filter: paths(renderToStaticMarkup(<FilterDismissRegular />)),
    error: paths(renderToStaticMarkup(<ErrorCircleRegular />)),
    cloudOff: paths(renderToStaticMarkup(<CloudOffRegular />)),
  };
  const iconOf = (root: HTMLElement) => {
    const drawn = paths(root.querySelector("span[aria-hidden]")?.innerHTML ?? "");
    return (Object.keys(ICONS) as (keyof typeof ICONS)[]).find((k) => ICONS[k] === drawn);
  };
  const TONES: {
    tone: "empty" | "filtered" | "unanswered" | "unread" | "error";
    icon: "own" | "filter" | "error" | "cloudOff";
    red: boolean;
    role: "alert" | "status" | null;
  }[] = [
    { tone: "empty", icon: "own", red: false, role: null },
    { tone: "filtered", icon: "filter", red: false, role: null },
    { tone: "unanswered", icon: "cloudOff", red: false, role: "status" },
    { tone: "unread", icon: "error", red: false, role: "alert" },
    { tone: "error", icon: "error", red: true, role: "alert" },
  ];

  it.each(TONES)("$tone: the $icon icon, red $red, role $role", (row) => {
    const { container } = render(
      <EmptyState
        icon={<DocumentTextRegular />}
        tone={row.tone}
        title="Could not load your reminders"
        detail="The agent did not answer. Nothing was read."
      />,
    );
    const root = container.firstElementChild as HTMLElement;
    expect({
      tone: row.tone,
      icon: iconOf(root),
      red: RED.test(rulesOf(root)),
      role: root.getAttribute("role"),
    }).toEqual(row);
    // The words are the same in every tone; only the icon, colour and role differ.
    expect(screen.getByText("Could not load your reminders")).toBeTruthy();
    expect(screen.getByText("The agent did not answer. Nothing was read.")).toBeTruthy();
  });
});
