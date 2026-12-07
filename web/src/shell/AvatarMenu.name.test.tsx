import { render, screen } from "@testing-library/react";
import type * as AvatarMenuModule from "./AvatarMenu";

// The theme hook reads matchMedia when its module loads, so the stub goes in
// before the menu is required.
(globalThis as unknown as { matchMedia: unknown }).matchMedia = (query: string) => ({
  matches: false,
  media: query,
  addEventListener: () => {},
  removeEventListener: () => {},
  addListener: () => {},
  removeListener: () => {},
});
/* eslint-disable @typescript-eslint/no-require-imports */
const { AvatarMenu } = require("./AvatarMenu") as typeof AvatarMenuModule;
/* eslint-enable @typescript-eslint/no-require-imports */

// The account button's name says what the button shows (WCAG 2.5.3, Label in
// Name): a person who says "click EU" reaches it. The initials come first, then
// the display name they are taken from; with no display name nothing is drawn
// but the person icon, and the name is the one it always was. The unsaved count
// is the same words in every state.

function draw(displayName: string | undefined, unsaved = 0) {
  render(
    <AvatarMenu
      displayName={displayName}
      unsaved={unsaved}
      spaces={[]}
      activeSpace=""
      onSwitchSpace={() => {}}
      links={[]}
      onOpenSettings={() => {}}
      onOpenWhatsNew={() => {}}
      restoreFocusTarget={{}}
    />,
  );
  return screen.getByRole("button", { name: /you and your settings/i });
}

// One row per state the name distinguishes: what is drawn, and the name.
const TABLE: Array<[string, string | undefined, number, string, string]> = [
  ["a display name", "Example User", 0, "EU", "EU: Example User, you and your settings"],
  [
    "a display name, two unsaved",
    "Example User",
    2,
    "EU",
    "EU: Example User, you and your settings, 2 unsaved changes",
  ],
  [
    "a display name, one unsaved",
    "Example User",
    1,
    "EU",
    "EU: Example User, you and your settings, 1 unsaved change",
  ],
  ["a one-word name", "Toolkit", 0, "T", "T: Toolkit, you and your settings"],
  ["a three-word name", "Mary Ann Lee", 0, "ML", "ML: Mary Ann Lee, you and your settings"],
  // Fluent's own rule decides what is drawn, and the name follows it: an aside in
  // brackets and punctuation are left out, a script it draws no initials for and an
  // all-digit name draw the icon, a name of four or more words draws one letter.
  [
    "a bracketed aside after the name",
    "John Smith (Contoso)",
    0,
    "JS",
    "JS: John Smith (Contoso), you and your settings",
  ],
  [
    "a bracketed aside before the name",
    "(Admin) John Smith",
    0,
    "JS",
    "JS: (Admin) John Smith, you and your settings",
  ],
  ["a Japanese name", "山田 太郎", 0, "", "You and your settings"],
  ["a Korean name", "김 민준", 0, "", "You and your settings"],
  ["an Arabic name", "محمد علي", 0, "", "You and your settings"],
  ["a CJK name, two unsaved", "山田 太郎", 2, "", "You and your settings, 2 unsaved changes"],
  [
    "a name of four or more words",
    "Anne-Marie de la Cruz",
    0,
    "A",
    "A: Anne-Marie de la Cruz, you and your settings",
  ],
  ["an all-digit name", "12345", 0, "", "You and your settings"],
  ["a leading underscore", "_john", 0, "J", "J: _john, you and your settings"],
  ["no display name", undefined, 0, "", "You and your settings"],
  ["an empty display name", "", 0, "", "You and your settings"],
  ["no display name, two unsaved", undefined, 2, "", "You and your settings, 2 unsaved changes"],
];

describe("the account button's name", () => {
  it.each(TABLE)("with %s", (_state, displayName, unsaved, shown, name) => {
    const button = draw(displayName, unsaved);
    expect(button.getAttribute("aria-label")).toBe(name);
    expect((button.textContent ?? "").trim()).toBe(shown);
  });

  it("contains, in order, the text the button draws", () => {
    const button = draw("Example User");
    const drawn = (button.textContent ?? "").trim();
    expect(drawn).not.toBe("");
    expect(button.getAttribute("aria-label")?.startsWith(drawn)).toBe(true);
  });
});
