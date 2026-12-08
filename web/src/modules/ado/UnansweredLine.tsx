import { Caption1, makeStyles, tokens } from "@fluentui/react-components";
import { unansweredLine } from "./focusWords";

// The quiet line under My Pull Requests naming the projects that did not answer
// beside the ones that did. A fact about the list, drawn plainly in the neutral
// tone -- the rows that loaded are real, so this is not a failure. The full
// failure, when no project answered, is the panel's own failed-read state.
// My Work has no such line: its one query is org-wide, as the CLI's is, so a
// failure there is the whole read failing and there is no project to name.

const useStyles = makeStyles({
  line: {
    display: "block",
    paddingTop: tokens.spacingVerticalXS,
    color: tokens.colorNeutralForeground3,
  },
});

export function UnansweredLine({
  projects,
  noun,
}: {
  /** The response's `unanswered`: each project once, in the Space's order. */
  projects: readonly string[] | undefined;
  /** What the list holds, plural: "items", "pull requests". */
  noun: string;
}) {
  const styles = useStyles();
  const line = unansweredLine(projects ?? [], noun);
  if (!line) return null;
  return (
    <Caption1 role="status" className={styles.line} data-unanswered-line="">
      {line}
    </Caption1>
  );
}
