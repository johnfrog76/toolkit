/**
 * Land on a card: the merge recorded, the issue closed, the card archived.
 *
 * A form over the CLI's `Land` verb (`POST /api/cmd/Land`), not a second
 * closer or archiver -- the bridge runs the verb, and the refetch is what takes
 * the card off the board. Offered on every Code Review card (cardActions.ts);
 * whether the pull request merged is the verb's question, not the board's. It
 * closes an issue other people read, so it asks first, in the one confirm
 * (shared/ConfirmDialog). A refusal -- the pull request is not merged yet, the
 * issue could not be closed -- keeps the dialog open with the verb's own sentence.
 *
 * The mutation lives in the dialog, which is drawn only once a person chose
 * Land, so a view that never offers it never touches it.
 */
import { useCallback, useState } from "react";
import type { ReactElement } from "react";
import { ConfirmDialog } from "../../shared/ConfirmDialog";
import { useLandCardMutation } from "./api.ado";
import type { PromptInfo } from "./api.ado";
import { commandResultMessage } from "./cliBridge";
import { itemWord } from "./confirmWords";
import { trackerName } from "./TrackerBadge";

type LandCard = Pick<PromptInfo, "file" | "name" | "title"> &
  Partial<Pick<PromptInfo, "linked" | "tracker" | "id" | "ado_url">>;

/** Offered when Land is reached from a drop on Done: the way to archive without closing. */
export interface ArchiveOnly {
  /** What stays open, for the sentence: the item's kind and number. */
  item: string | null;
  run: () => void;
}

/** The item opens a sentence with a capital ("Work item ..."); inside one it is lowercase ("work item ..."). */
function midSentence(item: string): string {
  return item.charAt(0).toLowerCase() + item.slice(1);
}

/** What the card is called, for the sentences. */
export function landName(card: LandCard): string {
  return card.name || card.title || card.file;
}

/** `what` for the confirm: the act, then what follows it. The item behind a card is
 *  named in its tracker's own word, and a card with none has no close to describe. */
export function landWhat(card: LandCard, archiveOnly?: ArchiveOnly) {
  const on = trackerName(card.tracker);
  const closes =
    card.linked === false
      ? " and"
      : `, the ${itemWord(card.tracker)} behind it is closed with a comment naming the commit, and`;
  return (
    <>
      Land <strong>{landName(card)}</strong>. Its merge is recorded on the card
      {closes} the card moves to the archive.
      {archiveOnly ? (
        <>
          {" "}
          Archive only moves the card
          {archiveOnly.item
            ? ` and does not close ${midSentence(archiveOnly.item)}${on ? ` on ${on}` : ""}`
            : ""}
          .
        </>
      ) : null}
    </>
  );
}

function LandConfirm({
  card,
  archiveOnly,
  onCancel,
  onLanded,
}: {
  card: LandCard;
  archiveOnly?: ArchiveOnly;
  onCancel: () => void;
  onLanded: (sentence: string) => void;
}) {
  const [land] = useLandCardMutation();
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<string | null>(null);

  const confirm = async () => {
    setBusy(true);
    setMessage(null);
    try {
      const result = await land({ file: card.file }).unwrap();
      if (result.status === "success") {
        onLanded(`Landed ${landName(card)} -- recorded, closed and archived.`);
        return;
      }
      setMessage(commandResultMessage(result, `${landName(card)} was not landed`));
    } catch {
      setMessage("Could not reach the agent. The card was not changed.");
    } finally {
      setBusy(false);
    }
  };

  return (
    <ConfirmDialog
      open
      what={landWhat(card, archiveOnly)}
      confirmLabel="Land"
      alternative={archiveOnly ? { label: "Archive only", onClick: archiveOnly.run } : undefined}
      busy={busy}
      message={message}
      onCancel={onCancel}
      onConfirm={() => void confirm()}
    />
  );
}

export function useLandCard(): {
  open: (card: PromptInfo, archiveOnly?: ArchiveOnly) => void;
  /** The confirm while a card asked for it; null otherwise. */
  dialog: ReactElement | null;
  /** The sentence said once a card landed. */
  landed: string | null;
  clearLanded: () => void;
} {
  const [card, setCard] = useState<PromptInfo | null>(null);
  const [archiveOnly, setArchiveOnly] = useState<ArchiveOnly | undefined>(undefined);
  const [landed, setLanded] = useState<string | null>(null);

  const open = useCallback((c: PromptInfo, only?: ArchiveOnly) => {
    setLanded(null);
    setArchiveOnly(only);
    setCard(c);
  }, []);

  // Keyed on the card, so choosing another card starts from nothing said.
  const dialog = card ? (
    <LandConfirm
      key={card.file}
      card={card}
      archiveOnly={
        archiveOnly
          ? {
              ...archiveOnly,
              run: () => {
                setCard(null);
                archiveOnly.run();
              },
            }
          : undefined
      }
      onCancel={() => setCard(null)}
      onLanded={(sentence) => {
        setLanded(sentence);
        setCard(null);
      }}
    />
  ) : null;

  return { open, dialog, landed, clearLanded: () => setLanded(null) };
}
