/**
 * The card surface: the one fill, stroke and corner a card item and a tile both
 * stand on. Both must resolve to it, so the two cannot drift.
 */
import { render } from "@testing-library/react";
import { FluentProvider } from "@fluentui/react-components";
import { rulesOf } from "../shell/kinds/panelShapeAssert";
import { fluentThemeFor } from "../shell/theme";
import { FIRST_LIGHT, themeById } from "../shell/themeList";
import type { ToolkitTheme } from "../shell/themeList";
import { cardSurface } from "./cardSurface";
import { Tile } from "./Tile";

const theme = themeById(FIRST_LIGHT) as ToolkitTheme;

describe("the card surface", () => {
  it("is the translucent fill, the neutral stroke and the small corner", () => {
    expect(cardSurface.backgroundColor).toContain("colorNeutralBackgroundAlpha");
    expect(cardSurface.borderTopColor).toContain("colorNeutralStroke1");
    expect(cardSurface.borderRadius).toContain("borderRadiusSmall");
  });

  it("is what a tile draws", () => {
    const { container } = render(
      <FluentProvider theme={fluentThemeFor(theme)}>
        <Tile id="meetings" title="Meetings" />
      </FluentProvider>,
    );
    const box =
      container.querySelector("[data-tile]") ?? container.firstElementChild!.firstElementChild!;
    const rules = rulesOf(box);
    expect(rules).toContain("var(--colorNeutralBackgroundAlpha)");
    expect(rules).toContain("var(--colorNeutralStroke1)");
    expect(rules).toContain("var(--borderRadiusSmall)");
  });
});
