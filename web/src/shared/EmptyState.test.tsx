import { render, screen } from "@testing-library/react";
import { DocumentTextRegular } from "@fluentui/react-icons";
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
});
