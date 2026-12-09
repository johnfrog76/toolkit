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

  it("is the same grey pill at zero, neither success nor failure", () => {
    render(
      <>
        <OpenCountBadge count={0} />
        <Badge color="informative" appearance="filled" size="medium" data-testid="ref">
          0 open
        </Badge>
        <Badge color="success" appearance="filled" size="medium" data-testid="success">
          0 open
        </Badge>
      </>,
    );
    const zero = screen.getAllByText("0 open")[0];
    expect(classOf(zero)).toEqual(classOf(screen.getByTestId("ref")));
    expect(classOf(zero)).not.toEqual(classOf(screen.getByTestId("success")));
  });

  it("reads at 4.5:1 or better in every theme the app ships", () => {
    for (const t of [...THEMES, ...Object.values(SKIN_THEMES)]) {
      const f = fluentThemeFor(t);
      const ratio = contrastRatio(f.colorNeutralForeground3, f.colorNeutralBackground5);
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
  it("say a failure to load: the page in its banner, the panel in the failed-read tone", () => {
    // The comments page draws its own red banner; the panel says it through the
    // frame's empty state, in its failed-read tone (the error icon, not red).
    const detail = fs.readFileSync(path.join(dir, "PRCommentsDetail.tsx"), "utf8");
    expect(detail).toMatch(/colorPaletteRedForeground1/);
    expect(detail).toMatch(/colorPaletteRedBackground1/);
    const list = fs.readFileSync(path.join(dir, "PRCommentsList.tsx"), "utf8");
    expect(list).toMatch(/tone:\s*"unread"/);
  });
});
