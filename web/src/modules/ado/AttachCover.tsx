import { useRef, useState } from "react";
import { Button, Caption1, makeStyles, tokens } from "@fluentui/react-components";
import { ImageAddRegular, ImageEditRegular } from "@fluentui/react-icons";
import { CardActions, ROW, defineRowMoves } from "../../shared/CardActions";
import type { CardAction } from "../../shared/CardActions";
import { ConfirmDialog } from "../../shared/ConfirmDialog";
import { noticeFor, unreachableNotice } from "../../shared/refusal";
import type { ConfirmNotice } from "../../shared/refusal";
import { ImageDropZone } from "../../shared/ImageDropZone";
import { StatusMessage } from "../../shared/StatusMessage";
import { STAMPS } from "../../shell/consts";
import { useAttachCoverMutation, useUploadAssetMutation } from "./api.ado";
import { imageLine } from "./CardCover";
import { buildCoverParams, commandResultMessage } from "./cliBridge";

// Attach a card's picture from the browser (docs/hub/cards.md, "A card's pictures").
// One writer still: the bytes go to the upload route,
// which answers a temp path and writes nothing into the hub; then the Cover
// verb runs through the bridge with that path. The page re-reads the card
// when the verb has written its line.
//
// Where the control lives: a VISIBLE drop zone, with a file
// picker and paste as the other ways in. With no cover the zone IS the
// cover's box, under the header: a short 180 px while empty, growing to the 16:10
// the picture will fill once there is one. With a cover, the header's actions
// take over: Replace cover, Add before, Delete the cover.

/** The card page's empty drop zone: short, so the card's own content stays in
 *  view. A picture, once held, takes the zone to the 16:10 the board shows. */
export const EMPTY_COVER_ZONE_HEIGHT = "180px";

const useStyles = makeStyles({
  zoneBox: { marginBottom: tokens.spacingVerticalM },
  row: {
    display: "flex",
    alignItems: "center",
    gap: tokens.spacingHorizontalS,
    marginTop: tokens.spacingVerticalS,
  },
});

type Kind = "cover" | "before";

export function useAttach(filename: string, onDone: () => void) {
  const [upload, uploadState] = useUploadAssetMutation();
  const [attach, attachState] = useAttachCoverMutation();
  const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<ConfirmNotice | null>(null);
  const busy = uploadState.isLoading || attachState.isLoading;

  const run = async (params: string[], doneWord: string) => {
    setError(null);
    setMessage(null);
    try {
      const result = await attach({ params }).unwrap();
      if (result.status === "success") {
        setMessage(commandResultMessage(result, doneWord));
        onDone();
        return true;
      }
      setError(noticeFor(result, commandResultMessage(result, doneWord)));
    } catch {
      setError(unreachableNotice("Could not reach the agent. Nothing was written."));
    }
    return false;
  };

  /** Upload the file, then the verb with the path it answered. */
  const send = async (file: File, kind: Kind) => {
    setError(null);
    setMessage(null);
    let path = "";
    try {
      path = (await upload({ file }).unwrap()).path;
    } catch (e) {
      const detail = (e as { data?: { detail?: string } } | undefined)?.data?.detail;
      setError(unreachableNotice(detail ?? "Could not upload the picture. Nothing was written."));
      return false;
    }
    return run(
      buildCoverParams({ card: filename, image: path, before: kind === "before" }),
      "Attached.",
    );
  };
  const remove = () => run(buildCoverParams({ card: filename, remove: true }), "Removed.");

  return { send, remove, busy, message, error, clearMessage: () => setMessage(null) };
}

/** A cover's own moves; deleting it is the vocabulary's Delete. */
const COVER_MOVES = defineRowMoves("cover", {
  replace: { word: "Replace cover", icon: ImageEditRegular },
  addBefore: { word: "Add before", icon: ImageAddRegular },
  replaceBefore: { word: "Replace before", icon: ImageAddRegular },
});

/** The header's actions for a card that has a cover: Replace, Add before, Delete. */
export function AttachActions({
  filename,
  title,
  content,
  onDone,
  onAsk,
}: {
  filename: string;
  /** What the card is called, for the confirm's question and the result line. */
  title: string;
  content: string;
  /** The cover was deleted: the page re-reads the card and says the sentence. */
  onDone: (said: string) => void;
  /** Open the dialog that holds a drop zone for this kind. */
  onAsk: (kind: Kind) => void;
}) {
  const hasCover = !!imageLine(content, STAMPS.cover);
  const hasBefore = !!imageLine(content, STAMPS.before);
  const [confirming, setConfirming] = useState(false);
  const { remove, busy, error } = useAttach(filename, () =>
    onDone(`Deleted the cover of "${title}".`),
  );
  if (!hasCover) return null;
  const secondary: CardAction[] = [
    (hasBefore ? COVER_MOVES.replaceBefore : COVER_MOVES.addBefore).action({
      onClick: () => onAsk("before"),
    }),
    ROW.delete.action({
      detail: "the cover",
      onClick: () => setConfirming(true),
      dividerBefore: true,
    }),
  ];
  return (
    <>
      <CardActions
        primaryAction={COVER_MOVES.replace.action({
          onClick: () => onAsk("cover"),
          disabled: busy,
        })}
        menuLabel="Actions for the cover"
        secondaryActions={secondary}
      />
      <ConfirmDialog
        open={confirming}
        what={`Delete the cover of "${title}"? The picture leaves the Space's assets/.`}
        confirmLabel="Delete"
        busy={busy}
        message={error}
        onConfirm={async () => {
          if (await remove()) setConfirming(false);
        }}
        onCancel={() => setConfirming(false)}
      />
    </>
  );
}

/** The zone in the cover's box when the card has no cover; and the dialog-less
 *  attach for a before or a replacement, drawn under the pictures when asked. */
export function AttachZone({
  filename,
  content,
  kind,
  onDone,
  onClose,
}: {
  filename: string;
  content: string;
  /** What the zone attaches; "cover" when the card has none, else what the header asked for. */
  kind: Kind;
  onDone: () => void;
  /** Present when the zone was opened from the header: Cancel closes it. */
  onClose?: () => void;
}) {
  const styles = useStyles();
  const [file, setFile] = useState<File | null>(null);
  // The button a dropped picture waits for: the zone names it and focuses it.
  const attachRef = useRef<HTMLButtonElement>(null);
  const { send, busy, message, error, clearMessage } = useAttach(filename, onDone);
  const hasCover = !!imageLine(content, STAMPS.cover);
  const label =
    kind === "before"
      ? imageLine(content, STAMPS.before)
        ? "Replace before"
        : "Add before"
      : hasCover
        ? "Replace cover"
        : "Add cover";
  return (
    <div className={styles.zoneBox} data-attach-zone={kind}>
      <ImageDropZone
        label={label}
        hint={
          kind === "before"
            ? "A snap of what was wrong."
            : "A snap of what landed: the card's picture on the board."
        }
        file={file}
        onFile={setFile}
        disabled={busy}
        emptyHeight={EMPTY_COVER_ZONE_HEIGHT}
        next={attachRef}
      />
      <div className={styles.row}>
        <Button
          ref={attachRef}
          appearance="primary"
          size="small"
          disabled={!file || busy}
          onClick={async () => {
            // Kept on success: the picture and its 16:10 box stay until the
            // card refetches and the page unmounts this zone, so it never
            // collapses to the empty height in between.
            if (file) await send(file, kind);
          }}
        >
          {busy ? "Attaching…" : label}
        </Button>
        {onClose ? (
          <Button appearance="secondary" size="small" onClick={onClose} disabled={busy}>
            Cancel
          </Button>
        ) : null}
        {error ? (
          <Caption1 role="alert" style={{ color: tokens.colorPaletteRedForeground1 }}>
            {error.text}
          </Caption1>
        ) : null}
      </div>
      {message ? (
        <StatusMessage status="success" onDismiss={clearMessage}>
          {message}
        </StatusMessage>
      ) : null}
    </div>
  );
}
