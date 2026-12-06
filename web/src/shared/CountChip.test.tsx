import fs from "node:fs";
import path from "node:path";
import { Badge } from "@fluentui/react-components";
import { render, screen } from "@testing-library/react";
import { AA_TEXT, contrastRatio } from "./accent";
import { CountChip, OpenCountBadge } from "./CountChip";
import { SKIN_THEMES, THEMES } from "../shell/themeList";
import { fluentThemeFor } from "../shell/theme";

const classOf = (el: HTMLElement) => el.className.split(/\s+/).filter(Boolean);

describe("the open-count badge", () => {
  it("is the grey count pill, not the danger colour", () => {
    render(
      <>
        <OpenCountBadge count={2} />
        <Badge color="informative" appearance="filled" size="medium" data-testid="ref">
          2 open
        </Badge>
        <Badge color="danger" appearance="filled" size="medium" data-testid="danger">
          2 open
        </Badge>
      </>,
    );
    const open = screen.getAllByText("2 open")[0];
    expect(classOf(open)).toEqual(classOf(screen.getByTestId("ref")));
    expect(classOf(open)).not.toEqual(classOf(screen.getByTestId("danger")));
  });

  it("shares its colour with the header's CountChip", () => {
    render(
      <>
        <CountChip count="2 open" />
        <OpenCountBadge count={2} />
        <Badge color="informative" appearance="filled" size="large" data-testid="large">
          x
        </Badge>
        <Badge color="informative" appearance="filled" size="medium" data-testid="medium">
          x
        </Badge>
      </>,
    );
    const chip = screen.getByText("2 open", { selector: "[data-panel-count]" });
    const row = screen.getAllByText("2 open").find((e) => e !== chip)!;
    const large = classOf(screen.getByTestId("large"));
    const medium = classOf(screen.getByTestId("medium"));
    const sizeOnly = new Set(
      [...large, ...medium].filter((c) => !(large.includes(c) && medium.includes(c))),
    );
    const without = (el: HTMLElement) =>
      classOf(el)
        .filter((c) => !sizeOnly.has(c))
        .sort();
    expect(without(chip)).toEqual(without(row));
    expect(classOf(chip)).toEqual(large);
    expect(classOf(row)).toEqual(medium);
  });

  it("is the green success badge at zero, the done state", () => {
    render(
      <>
        <OpenCountBadge count={0} />
        <Badge color="success" appearance="filled" size="medium" data-testid="done">
          0 open
        </Badge>
      </>,
    );
    expect(classOf(screen.getAllByText("0 open")[0])).toEqual(classOf(screen.getByTestId("done")));
  });

  it("reads at 4.5:1 or better in every theme the app ships", () => {
    for (const t of [...THEMES, ...Object.values(SKIN_THEMES)]) {
      const f = fluentThemeFor(t);
      const ratio = contrastRatio(f.colorNeutralForeground3, f.colorNeutralBackground5);
      expect({ theme: t.id, ok: ratio >= AA_TEXT }).toEqual({ theme: t.id, ok: true });
    }
  });

  // Fluent's filled success: colorNeutralForegroundOnBrand on colorPaletteGreenBackground3.
  it("reads at 4.5:1 or better at zero in every theme the app ships", () => {
    for (const t of [...THEMES, ...Object.values(SKIN_THEMES)]) {
      const f = fluentThemeFor(t);
      const ratio = contrastRatio(f.colorNeutralForegroundOnBrand, f.colorPaletteGreenBackground3);
      expect({ theme: t.id, ok: ratio >= AA_TEXT }).toEqual({ theme: t.id, ok: true });
    }
  });
});

describe("the PR comments files", () => {
  const dir = path.join(__dirname, "..", "modules", "ado");
  it("draw no open count in the danger colour", () => {
    for (const f of ["PRCommentsList.tsx", "PRCommentsDetail.tsx"]) {
      const src = fs.readFileSync(path.join(dir, f), "utf8");
      expect(src).not.toMatch(/<Badge[^>]*color="danger"/);
      expect(src).not.toMatch(/"danger"\s*:/);
    }
  });
  it("keep the error banner in red", () => {
    for (const f of ["PRCommentsList.tsx", "PRCommentsDetail.tsx"]) {
      const src = fs.readFileSync(path.join(dir, f), "utf8");
      expect(src).toMatch(/colorPaletteRedForeground1/);
      expect(src).toMatch(/colorPaletteRedBackground1/);
    }
  });
});
