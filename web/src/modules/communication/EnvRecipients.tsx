import { Caption1, makeStyles, mergeClasses, tokens } from "@fluentui/react-components";
import { InfoTip } from "../../shared/InfoTip";
import { Tile } from "../../shared/Tile";
import { useOpenSettings } from "../../shell/cards";
import { TEAMS_MESSAGES_OPENS } from "../ado/envCards";
import type { CommunicationEnv, CommunicationRecipient } from "./api.communication";
import {
  RECIPIENTS_TITLE,
  RECIPIENT_STATE_LABEL,
  recipientHowTo,
  recipientLabel,
  recipientState,
} from "./recipientState";

/** Where a recipient was declared, in the words a person uses. */
export const SCOPE_LABEL: Record<CommunicationRecipient["scope"], string> = {
  managerWorkflow: "Every Space",
  org: "This Space",
};

const useStyles = makeStyles({
  row: {
    display: "flex",
    alignItems: "center",
    flexWrap: "wrap",
    columnGap: tokens.spacingHorizontalXS,
    minWidth: 0,
  },
  name: { color: tokens.colorNeutralForeground2, flexBasis: "100%" },
  state: { color: tokens.colorNeutralForeground3 },
  dot: {
    display: "inline-block",
    width: "8px",
    height: "8px",
    flexShrink: 0,
    borderRadius: tokens.borderRadiusCircular,
    backgroundColor: tokens.colorNeutralForeground3,
  },
  // Ready is the one state with a colour, and its word says so too.
  dotReady: { backgroundColor: tokens.colorStatusSuccessBackground3 },
});

/**
 * The Environment panel's Teams messages card (#689), one of its two grouped
 * cards: its title, the recipient, and the recipient's state in a few neutral
 * words with where it was declared (recipientState.ts, shared with the send
 * button). With more than one recipient the line counts them and each row
 * names its own.
 *
 * None is red and none is an instruction: how to set a webhook up, and the
 * variable's name, are behind each row's info icon, and the card's `›` opens
 * the Settings drawer on "Can it post to Teams for me?". A webhook is an
 * environment variable the toolkit never writes, so it is never offered as a
 * field. The webhook URL never reaches the page.
 */
export function EnvRecipients({ communication }: { communication: CommunicationEnv }) {
  const styles = useStyles();
  const openSettings = useOpenSettings();
  const { recipients, retroChannel, sendingOff } = communication;
  if (recipients.length === 0) return null;
  const one = recipients.length === 1;
  const subtitle = one
    ? recipientLabel(recipients[0], retroChannel)
    : `${recipients.length} recipients`;
  return (
    <Tile
      id="env-teams"
      title={RECIPIENTS_TITLE}
      nameBefore="Open "
      nameAfter=" settings"
      subtitle={subtitle}
      onOpen={() => openSettings(TEAMS_MESSAGES_OPENS)}
      data={{ "data-env-card": "teams" }}
    >
      {recipients.map((r) => {
        const state = recipientState(r, sendingOff);
        const label = recipientLabel(r, retroChannel);
        return (
          <div
            key={`${r.scope}:${r.key}`}
            className={styles.row}
            data-recipient={r.key}
            data-state={state}
          >
            {one ? null : <Caption1 className={styles.name}>{label}</Caption1>}
            <span
              className={mergeClasses(styles.dot, state === "ready" && styles.dotReady)}
              aria-hidden="true"
            />
            <Caption1 className={styles.state}>
              {RECIPIENT_STATE_LABEL[state]} · {SCOPE_LABEL[r.scope]}
            </Caption1>
            <InfoTip label={`About ${label}`} content={recipientHowTo(r, state)} />
          </div>
        );
      })}
    </Tile>
  );
}
