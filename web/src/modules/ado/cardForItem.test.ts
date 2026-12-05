import table from "./fixtures/card-for-item.json";
import { cardForItem, cardsById } from "./cardForItem";
import type { PromptInfo } from "./api.ado";

// The match over one table (fixtures/card-for-item.json): every row's item, and
// the card it opens or none. MyWork.test.tsx draws the same table as rows.
const cards = cardsById(table.cards as unknown as PromptInfo[]);

describe("which tracker row has a card", () => {
  it.each(table.rows.map((r) => [r.item, r.card, r.why] as const))(
    "row %s -> %s (%s)",
    (item, file) => {
      expect(cardForItem(cards, item)?.file ?? null).toBe(file);
      // An id is a string; the row's number and its string read the same.
      expect(cardForItem(cards, String(item))?.file ?? null).toBe(file);
    },
  );

  it("no card list yet is no match, never an error", () => {
    expect(cardForItem(cardsById(undefined), 141)).toBeUndefined();
  });

  it("two cards with one id: the first listed is the one a row opens", () => {
    const two = cardsById([
      { file: "141-first.md", id: "141", status: "Active" },
      { file: "141-second.md", id: "141", status: "Backlog" },
    ] as unknown as PromptInfo[]);
    expect(cardForItem(two, 141)?.file).toBe("141-first.md");
  });
});
