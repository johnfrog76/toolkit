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
import { CardItem } from "../shell/CardItem";
import { ROW } from "./CardActions";
import { cardSurface } from "./cardSurface";
import { Tile } from "./Tile";

const theme = themeById(FIRST_LIGHT) as ToolkitTheme;

describe("the card surface", () => {
  it("is the card fill, the neutral stroke and the small corner", () => {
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
    expectSurface(container.querySelector("[data-tile]")!);
  });

  // The other side of the pair: a card item that typed its own fill, stroke or corner
  // again would pass the test above and still drift from the tile.
  it("is what a card item draws", () => {
    const { container } = render(
      <FluentProvider theme={fluentThemeFor(theme)}>
        <CardItem
          data={{
            title: "Weekly 1:1",
            meta: [{ text: "file.md" }],
            primary: ROW.open.action({ detail: "the session", onClick: () => undefined }),
          }}
        />
      </FluentProvider>,
    );
    expectSurface(container.querySelector("[data-card-item]")!);
  });
});

function expectSurface(box: Element) {
  const rules = rulesOf(box);
  expect(rules).toContain("var(--colorNeutralBackgroundAlpha)");
  expect(rules).toContain("var(--colorNeutralStroke1)");
  expect(rules).toContain("var(--borderRadiusSmall)");
}
