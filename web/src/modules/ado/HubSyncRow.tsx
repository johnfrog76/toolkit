import { useEffect, useRef, useState } from "react";
import type { ReactNode } from "react";
import { Button, tokens } from "@fluentui/react-components";
import { ArrowSyncRegular } from "@fluentui/react-icons";
import { useCheckHubSyncMutation } from "../../shell/api";
import type { HubSync } from "../../shell/api";
import { useOpenSettings } from "../../shell/cards";
import { Tile } from "../../shared/Tile";
import { useRunCommandMutation } from "./api.ado";
import { commandResultMessage } from "./cliBridge";
import { OFF_WORDS, hubSyncWords } from "./hubSync";

// The Environment panel's Store sync card (docs/CONFIGURATION.md, "Syncing the
// hub from the web app"), one of its two grouped cards (#689). Two states, the
// inventory's storeSync row:
//
//   on   storeSync is git. The card says how far the hub is from its remote and,
//        under the card's own button, offers Sync the hub, which runs the Sync
//        verb through the bridge and shows what the verb said -- what was pulled
//        and pushed, or its own refusal. A conflict is not resolved here: the
//        verb refuses, the terminal resolves.
//   off  anything else. The card says Off, and draws no button and no numbers.
//
// Its `›` opens Settings at storeSync. The distance from a remote is a state,
// not a check, and is drawn plainly; only a local read that failed is a failing
// check, which the panel draws at the top (`failMarker`).
//
// Opening this card is one of the only two things that fetch: once, on mount.
// Sync the hub is the other. Nothing here fetches on a timer.

/** The bridge verb Sync the hub runs: the CLI's own Sync (Scripts/Sync-Prompts.ps1). */
export const SYNC_VERB = "Sync";

const LABEL = "Store sync";

/**
 * `failMarker`, given by the panel while the hub's local read failed
 * (`sync.error`): the card is drawn as a failing check -- the marker, its line in
 * the error colour, named `Fix Store sync in Settings` -- and sits at the top.
 * Not yet fetched, behind and ahead are states, and are drawn plainly.
 */
export function HubSyncRow({ sync, failMarker }: { sync: HubSync; failMarker?: ReactNode }) {
  const openSettings = useOpenSettings();
  const [check] = useCheckHubSyncMutation();
  const [runCommand, { isLoading: syncing }] = useRunCommandMutation();
  const [answer, setAnswer] = useState<string | null>(null);
  const on = sync.state === "on";

  // Once per opening of the page. The ref holds it to one through React's
  // development double-mount; the agent holds a second opening inside its TTL
  // to the answer it already has.
  const asked = useRef(false);
  useEffect(() => {
    if (!on || asked.current) return;
    asked.current = true;
    void check();
  }, [on, check]);

  const syncNow = async () => {
    setAnswer(null);
    try {
      const result = await runCommand({ name: SYNC_VERB }).unwrap();
      setAnswer(commandResultMessage(result, "Sync finished and said nothing."));
    } catch {
      setAnswer("✗ Failed: the agent did not answer, so nothing was synced.");
    }
    // Sync pulled and pushed (or refused); read where that left the hub.
    void check({ refresh: true });
  };

  const words = hubSyncWords(sync);
  const line = on ? `git · ${words ? words.parts.join(" and ") : ""}` : "Off";
  const described = on ? line : `Off · ${sync.storeSync} -- ${OFF_WORDS}`;

  return (
    <Tile
      id="env-store-sync"
      title={LABEL}
      nameBefore={failMarker != null ? "Fix " : "Open "}
      nameAfter={failMarker != null ? " in Settings" : " settings"}
      tone={failMarker != null ? "danger" : "default"}
      marker={failMarker}
      subtitle={line}
      described={described}
      onOpen={() => openSettings("storeSync")}
      data={{
        "data-testid": "hub-sync-row",
        "data-env-card": "storeSync",
        ...(failMarker != null ? { "data-failing": "true" } : {}),
      }}
    >
      {on ? (
        <>
          <div>
            <Button
              size="small"
              icon={<ArrowSyncRegular />}
              disabled={syncing}
              onClick={() => void syncNow()}
            >
              {syncing ? "Syncing..." : "Sync the hub"}
            </Button>
          </div>
          {answer != null && (
            <pre
              data-testid="hub-sync-answer"
              style={{
                whiteSpace: "pre-wrap",
                fontFamily: tokens.fontFamilyMonospace,
                fontSize: tokens.fontSizeBase200,
                margin: 0,
                padding: tokens.spacingVerticalXS,
                background: tokens.colorNeutralBackground3,
                borderRadius: tokens.borderRadiusSmall,
              }}
            >
              {answer}
            </pre>
          )}
        </>
      ) : null}
    </Tile>
  );
}
