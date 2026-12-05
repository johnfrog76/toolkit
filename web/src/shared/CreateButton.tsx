import { Button, Tooltip } from "@fluentui/react-components";
import { AddRegular } from "@fluentui/react-icons";

export interface CreateButtonProps {
  /** The dialog's own title, word for word; for a `labelled` button, the
   *  same words in sentence case. */
  label: string;
  onClick: () => void;
  disabled?: boolean;
  /** Set, the word is drawn beside the +, in the subtle button's own neutral
   *  colour: for a + that makes something other than what its neighbours'
   *  make, so it reads as what it is without a hover. */
  labelled?: boolean;
}

/**
 * The card's footer **+** -- how every card that makes something says so.
 *
 * Six cards drew their own: two wore a tooltip that named the thing, three a
 * bare `title` ("New item", "New session"), one an aria-label and a title that
 * disagreed in case with the dialog it opened. One component now, and one rule
 * for its words: the `label` is the title of the dialog it opens, so the
 * button promises exactly what appears. An icon-only + takes the title word
 * for word as its tooltip and accessible name ("New Growth Item" opens "New
 * Growth Item"). A `labelled` button shows the same words in sentence case
 * ("New ADO item" opens "New ADO Item"): a visible button reads as a sentence,
 * a dialog title is title case.
 */
export function CreateButton({ label, onClick, disabled, labelled }: CreateButtonProps) {
  // The word never truncates: it is short, and a cut-off "New GitHub iss..."
  // would bring back the ambiguity the word is there to remove. The foot gives
  // it the room; the pager in the middle is what gives way.
  if (labelled) {
    return (
      <Button
        icon={<AddRegular />}
        size="small"
        appearance="subtle"
        onClick={onClick}
        disabled={disabled}
        style={{ whiteSpace: "nowrap" }}
        data-create-labelled=""
      >
        {label}
      </Button>
    );
  }
  return (
    <Tooltip content={label} relationship="label">
      <Button
        icon={<AddRegular />}
        size="small"
        appearance="subtle"
        onClick={onClick}
        disabled={disabled}
      />
    </Tooltip>
  );
}
