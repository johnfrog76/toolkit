/**
 * Archive, from Active Cards' row menu: the board's drop on Done, as a hook.
 *
 * "Are you sure?", then `Archive card "<title>"?`, Cancel and Archive -- the
 * board's own confirm (DoneConfirm), not a second one. On Archive, a card whose
 * pull request merged is landed through the CLI's `Land` verb (the merge
 * recorded, the item closed with a comment, the card archived); otherwise -- not
 * merged, a tracker that does not answer, no pull request at all -- it is only
 * archived, and keeps any `PR URL:` line so `Land` can run later. No item in
 * the web UI says Land: it is the CLI's verb.
 *
 * The result line says what happened, in the question's words:
 * `Archived "<title>". Work item #<n> closed.` -- or the verb's own refusal.
 *
 * The mutations live in the dialog, which is drawn only once a person chose
 * Archive, so a view that never archives never touches them.
 */
import { useCallback, useState } from "react";
import type { ReactElement } from "react";
import type { PromptInfo } from "./api.ado";
import { archiveResult } from "./confirmWords";
import { DoneConfirm } from "./DoneConfirm";

export interface ArchiveResult {
  tone: "success" | "error";
  text: string;
  /** Already said by the one live region: shown, not read again. */
  silent?: boolean;
}

export function useArchiveCard(): {
  open: (card: PromptInfo) => void;
  /** The confirm while a card asked for it; null otherwise. */
  dialog: ReactElement | null;
  /** The result line once the act ran: what happened, or the verb's refusal. */
  result: ArchiveResult | null;
  clearResult: () => void;
} {
  const [card, setCard] = useState<PromptInfo | null>(null);
  const [result, setResult] = useState<ArchiveResult | null>(null);

  const open = useCallback((c: PromptInfo) => {
    setResult(null);
    setCard(c);
  }, []);
  const clearResult = useCallback(() => setResult(null), []);

  // Keyed on the card, so choosing another card starts from nothing said.
  const dialog = card ? (
    <DoneConfirm
      key={card.file}
      card={card}
      onCancel={() => setCard(null)}
      onDone={(done) => {
        setResult(archiveResult(done));
        setCard(null);
      }}
    />
  ) : null;

  return { open, dialog, result, clearResult };
}
