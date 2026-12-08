import { act, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { CardActions, ROW, defineRowMoves } from "./CardActions";
import type { CardAction } from "./CardActions";
import { ConfirmDialog } from "./ConfirmDialog";
import { StatusMessage } from "./StatusMessage";
import { CheckmarkCircleRegular } from "@fluentui/react-icons";
import {
  announced,
  cardActionPending,
  failedWords,
  resetCardActionOutcome,
  settleCardAction,
} from "./cardActionOutcome";

// After a card's act: one polite sentence in the move's own word, and focus
// somewhere a keyboard can carry on from -- the card's own trigger while the
// card is on screen, else the next card in its list (the previous one if it was
// the last), else the list's heading. A failure is said and moves nothing.

const OWN = defineRowMoves("test", {
  snooze: { word: "Snooze", icon: CheckmarkCircleRegular, differentMove: "a test row" },
});

afterEach(() => resetCardActionOutcome());

describe("the words, from the vocabulary", () => {
  it("each followed move says its act in its own word", () => {
    expect(ROW.archive.action().done).toBe("Archived");
    expect(ROW.archive.action({ detail: "as shipped" }).done).toBe("Archived");
    expect(ROW.move.action({ detail: "In Progress" }).done).toBe("Moved to In Progress");
    expect(ROW.complete.action().done).toBe("Completed");
    expect(ROW.delete.action({ detail: "the cover" }).done).toBe("Deleted");
    expect(ROW.copy.action({ detail: "reference" }).done).toBe("Copied");
  });

  it("a move that opens something, or a module's own, is not followed", () => {
    expect(ROW.open.action({ detail: "the card" }).done).toBeUndefined();
    expect(ROW.external.action({ detail: "GitHub", href: "https://x" }).done).toBeUndefined();
    expect(OWN.snooze.action().done).toBeUndefined();
  });

  it("a failure says Not and the word", () => {
    expect(failedWords("Archived")).toBe("Not archived");
    expect(failedWords("Moved to In Progress")).toBe("Not moved to In Progress");
  });
});

/** A lane of cards: a heading, then a list -- or, with none, only the heading. */
function Lane({
  title,
  cards,
  actions,
}: {
  title: string;
  cards: string[];
  actions: (card: string) => CardAction[];
}) {
  return (
    <section aria-label={title}>
      <h2>{title}</h2>
      {cards.length ? (
        <ul>
          {cards.map((c) => (
            <li key={c}>
              <span>{c}</span>
              <CardActions menuLabel={`Actions for ${c}`} secondaryActions={actions(c)} />
            </li>
          ))}
        </ul>
      ) : (
        <p>Nothing here.</p>
      )}
    </section>
  );
}

function Board({
  lanes,
  actions,
}: {
  lanes: Record<string, string[]>;
  actions: (card: string) => CardAction[];
}) {
  return (
    <div>
      {Object.entries(lanes).map(([title, cards]) => (
        <Lane key={title} title={title} cards={cards} actions={actions} />
      ))}
      <button type="button">After the board</button>
    </div>
  );
}

const menuOf = (card: string) => screen.getByRole("button", { name: `Actions for ${card}` });

async function pick(card: string, item: string) {
  fireEvent.click(menuOf(card));
  fireEvent.click(await screen.findByRole("menuitem", { name: item }));
}

/** The act's answer, as a view gives it: settled, then the list re-read. */
function answer(ok: boolean, reason?: string): boolean {
  let said = false;
  act(() => {
    said = settleCardAction(ok, reason);
  });
  return said;
}

const archiveAndMove = () => [
  ROW.move.action({ detail: "Doing", onClick: () => {} }),
  ROW.archive.action({ onClick: () => {} }),
  ROW.copy.action({ detail: "name", onClick: () => {} }),
  OWN.snooze.action({ onClick: () => {} }),
  ROW.external.action({ detail: "GitHub", href: "https://example.test/1" }),
];

describe("what is said", () => {
  it("each act is said once, in its word, and a second answer says nothing more", async () => {
    render(<Board lanes={{ Todo: ["a", "b"] }} actions={archiveAndMove} />);
    for (const [item, words] of [
      ["Move to Doing", "Moved to Doing"],
      ["Archive", "Archived"],
      ["Copy name", "Copied"],
    ] as const) {
      await pick("a", item);
      expect(answer(true)).toBe(true);
      await waitFor(() => expect(announced()).toBe(words));
      // Nothing is waiting any more: a second answer is not a second announcement.
      expect(answer(true)).toBe(false);
      expect(announced()).toBe(words);
    }
  });

  it("a failure says Not and the reason", async () => {
    render(<Board lanes={{ Todo: ["a"] }} actions={archiveAndMove} />);
    await pick("a", "Archive");
    answer(false, "The agent did not answer.");
    await waitFor(() => expect(announced()).toBe("Not archived. The agent did not answer."));
  });

  it("the one live region is polite and stays in the page", async () => {
    render(<Board lanes={{ Todo: ["a"] }} actions={archiveAndMove} />);
    const regions = document.querySelectorAll("[data-card-action-announcer]");
    expect(regions).toHaveLength(1);
    expect(regions[0].getAttribute("aria-live")).toBe("polite");
  });

  it("an act that opens something, or a module's own, leaves nothing waiting", async () => {
    const open = jest.spyOn(window, "open").mockImplementation(() => null);
    render(<Board lanes={{ Todo: ["a"] }} actions={archiveAndMove} />);
    await pick("a", "Archive");
    expect(cardActionPending()).toBe(true);
    await pick("a", "Open on GitHub");
    expect(cardActionPending()).toBe(false);
    await pick("a", "Archive");
    await pick("a", "Snooze");
    expect(cardActionPending()).toBe(false);
    expect(answer(true)).toBe(false);
    open.mockRestore();
  });

  it("a cancelled confirm leaves nothing waiting", async () => {
    function Confirming() {
      return (
        <>
          <Board lanes={{ Todo: ["a"] }} actions={archiveAndMove} />
          <ConfirmDialog
            open
            what="Archive a?"
            confirmLabel="Archive"
            onConfirm={() => {}}
            onCancel={() => {}}
          />
        </>
      );
    }
    render(<Confirming />);
    // The menu is behind the dialog; the act is noted as the menu would note it.
    act(() => {
      fireEvent.click(menuOf("a"));
    });
    fireEvent.click(await screen.findByRole("menuitem", { name: "Archive" }));
    expect(cardActionPending()).toBe(true);
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    expect(cardActionPending()).toBe(false);
  });

  it("a result line already said is shown silent; otherwise it is its own live region", () => {
    const { rerender } = render(
      <StatusMessage status="success" silent>
        Moved a
      </StatusMessage>,
    );
    expect(screen.queryByRole("status")).toBeNull();
    rerender(<StatusMessage status="error">Not moved</StatusMessage>);
    expect(screen.getByRole("alert")).toBeTruthy();
  });
});

describe("where focus lands", () => {
  it("on the card's own trigger while the card is still on screen", async () => {
    render(<Board lanes={{ Todo: ["a", "b"] }} actions={archiveAndMove} />);
    await pick("b", "Copy name");
    // Focus fell to the page, as it does when the trigger spun and came back.
    act(() => (document.activeElement as HTMLElement).blur());
    answer(true);
    await waitFor(() => expect(document.activeElement).toBe(menuOf("b")));
  });

  it("on the card's trigger in its new lane, when it left its lane", async () => {
    const { rerender } = render(
      <Board lanes={{ Todo: ["a", "b"], Doing: [] }} actions={archiveAndMove} />,
    );
    await pick("a", "Move to Doing");
    answer(true);
    rerender(<Board lanes={{ Todo: ["b"], Doing: ["a"] }} actions={archiveAndMove} />);
    await waitFor(() => expect(document.activeElement).toBe(menuOf("a")));
    expect(menuOf("a").closest("section")?.getAttribute("aria-label")).toBe("Doing");
  });

  it("on the next card in the list when the card left it", async () => {
    const { rerender } = render(
      <Board lanes={{ Todo: ["a", "b", "c"] }} actions={archiveAndMove} />,
    );
    await pick("b", "Archive");
    answer(true);
    rerender(<Board lanes={{ Todo: ["a", "c"] }} actions={archiveAndMove} />);
    await waitFor(() => expect(document.activeElement).toBe(menuOf("c")));
  });

  it("on the previous card when it was the last", async () => {
    const { rerender } = render(
      <Board lanes={{ Todo: ["a", "b", "c"] }} actions={archiveAndMove} />,
    );
    await pick("c", "Archive");
    answer(true);
    rerender(<Board lanes={{ Todo: ["a", "b"] }} actions={archiveAndMove} />);
    await waitFor(() => expect(document.activeElement).toBe(menuOf("b")));
  });

  it("on the list's heading when no card is left in it", async () => {
    const { rerender } = render(<Board lanes={{ Todo: ["a"] }} actions={archiveAndMove} />);
    await pick("a", "Archive");
    answer(true);
    rerender(<Board lanes={{ Todo: [] }} actions={archiveAndMove} />);
    const heading = screen.getByRole("heading", { name: "Todo" });
    await waitFor(() => expect(document.activeElement).toBe(heading));
    // Reachable by script, not a new Tab stop.
    expect(heading.getAttribute("tabindex")).toBe("-1");
  });

  it("the next Tab goes on from where focus landed", async () => {
    const { rerender } = render(<Board lanes={{ Todo: ["a", "b"] }} actions={archiveAndMove} />);
    await pick("a", "Archive");
    answer(true);
    rerender(<Board lanes={{ Todo: ["b"] }} actions={archiveAndMove} />);
    await waitFor(() => expect(document.activeElement).toBe(menuOf("b")));
    // What follows the landing place in the page's order is what Tab reaches next.
    const order = Array.from(document.querySelectorAll<HTMLElement>("button"));
    expect(order[order.indexOf(menuOf("b")) + 1].textContent).toBe("After the board");
  });

  it("is not moved off an element a person is on", async () => {
    const { rerender } = render(<Board lanes={{ Todo: ["a", "b"] }} actions={archiveAndMove} />);
    await pick("a", "Archive");
    const elsewhere = screen.getByRole("button", { name: "After the board" });
    act(() => elsewhere.focus());
    answer(true);
    rerender(<Board lanes={{ Todo: ["b"] }} actions={archiveAndMove} />);
    await waitFor(() => expect(announced()).toBe("Archived"));
    expect(document.activeElement).toBe(elsewhere);
  });

  it("a failure moves nothing: the card stays, and so does focus", async () => {
    render(<Board lanes={{ Todo: ["a", "b"] }} actions={archiveAndMove} />);
    await pick("a", "Archive");
    const elsewhere = screen.getByRole("button", { name: "After the board" });
    act(() => elsewhere.focus());
    answer(false, "Refused.");
    await waitFor(() => expect(announced()).toBe("Not archived. Refused."));
    expect(document.activeElement).toBe(elsewhere);
  });

  it("a failure that lost focus puts it back on the card's trigger, not the next card", async () => {
    render(<Board lanes={{ Todo: ["a", "b"] }} actions={archiveAndMove} />);
    await pick("a", "Archive");
    act(() => (document.activeElement as HTMLElement).blur());
    answer(false);
    await waitFor(() => expect(document.activeElement).toBe(menuOf("a")));
  });
});
