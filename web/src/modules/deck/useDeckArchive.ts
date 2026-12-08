import { useState } from "react";
import { useGetEnvQuery } from "../../shell/api";
import { useWriteConfigMutation } from "../ado/api.ado";
import { commandResultMessage } from "../ado/cliBridge";
import { archiveEdit, archivedIds } from "./deckList";
import { settleCardAction } from "../../shared/cardActionOutcome";

/**
 * This machine's put-away list (`deck.archived`), read from `/env` and written
 * through PUT /api/config -> `Config -Set`, the one writer. The write
 * invalidates `/env`, so the list and the page catch up when it lands. The deck
 * file is never touched.
 */
export function useDeckArchive() {
  const { data: env } = useGetEnvQuery();
  const archived = archivedIds(env?.config?.deckArchived);
  const [writeConfig, { isLoading: busy }] = useWriteConfigMutation();
  const [refusal, setRefusal] = useState<string | null>(null);
  // Archive from the page's menu is said once by the one live region
  // (shared/cardActionOutcome); a refusal it said is then shown, not read again.
  const [silent, setSilent] = useState(false);

  const setArchived = async (id: string, put: boolean) => {
    setRefusal(null);
    let refused: string | null = null;
    try {
      const { result } = await writeConfig(archiveEdit(archived, id, put)).unwrap();
      if (result.status !== "success") refused = commandResultMessage(result, "Saved.");
    } catch {
      refused = "Could not reach the agent. Nothing was written.";
    }
    setSilent(settleCardAction(!refused, refused));
    setRefusal(refused);
  };

  return {
    archived,
    isArchived: (id: string) => archived.includes(id),
    setArchived,
    busy,
    refusal,
    silent,
    clearRefusal: () => setRefusal(null),
  };
}
