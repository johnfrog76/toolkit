import { useSyncExternalStore } from "react";
import { makeStyles, tokens } from "@fluentui/react-components";
import { StatusMessage } from "../shared/StatusMessage";

// A page's word that has to outlive the page. A write a page started can be
// answered after the person has gone to another page -- a held send flushed on
// the way out, then refused -- and the page that would have said so is gone.
// The page hands the sentence here instead, and the shell draws it above
// whatever page is open now, in the strip row the shell keeps for itself (the
// agent banner, the sign-in strip), until it is dismissed.
// A module may import from the shell, never the other way round, so the list
// lives here and a page only calls `postShellNotice`.

export interface ShellNotice {
  id: number;
  text: string;
}

let notices: readonly ShellNotice[] = [];
let nextId = 0;
const listeners = new Set<() => void>();

function emit(): void {
  listeners.forEach((fn) => fn());
}

/** Say a refusal the page that caused it can no longer say. */
export function postShellNotice(text: string): void {
  notices = [...notices, { id: ++nextId, text }];
  emit();
}

export function dismissShellNotice(id: number): void {
  notices = notices.filter((n) => n.id !== id);
  emit();
}

/** For a test: the shell with nothing to say. */
export function clearShellNotices(): void {
  notices = [];
  emit();
}

function subscribe(fn: () => void): () => void {
  listeners.add(fn);
  return () => listeners.delete(fn);
}

export function useShellNotices(): readonly ShellNotice[] {
  return useSyncExternalStore(
    subscribe,
    () => notices,
    () => notices,
  );
}

const useStyles = makeStyles({
  notices: { marginBottom: tokens.spacingVerticalM },
});

/** The shell's own row of notices, each an error message with Dismiss. */
export function ShellNotices() {
  const styles = useStyles();
  const list = useShellNotices();
  if (list.length === 0) return null;
  return (
    <div className={styles.notices} data-testid="shell-notices">
      {list.map((n) => (
        <StatusMessage key={n.id} status="error" onDismiss={() => dismissShellNotice(n.id)}>
          {n.text}
        </StatusMessage>
      ))}
    </div>
  );
}
