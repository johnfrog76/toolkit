import { useDeferredValue, useState } from "react";
import { useUserRefetch } from "../../hooks/useUserRefetch";
import { useNavigate } from "react-router";
import { Button } from "@fluentui/react-components";
import {
  CloudRegular,
  DocumentAddRegular,
  CheckmarkCircleRegular,
  PinRegular,
  PinOffRegular,
} from "@fluentui/react-icons";
import { ROW, defineRowMoves } from "../../shared/CardActions";
import { ActionDialog } from "./ActionDialog";
import { ALL_VALUE } from "./axisOptions";
import { focusFilterButton } from "../../shared/FilterBar";
import { FOCUS_WORDS, WORK_DEFAULT_STATE } from "./focusWords";
import { useFocusChoice } from "./focusChoices";
import type { ActionDialogTab } from "./ActionDialog";
import { useEditWorkItemMutation, useGetStatusQuery, useGetWorkItemsQuery } from "./api.ado";
import type { CommandResponse } from "./api.ado";
import { commandResultMessage } from "./cliBridge";
import {
  ISSUE_DEFAULTS,
  filterIssues,
  issueFilterSummary,
  issueMatches,
  pinnedFirst,
} from "./issueAxes";
import type { IssueFilterChoice } from "./issueAxes";
import { narrowedCount } from "../../shared/filterAxes";
import { effectiveIssueChoice, useIssueChoices } from "./useIssueChoices";
import { useGetEnvQuery } from "../../shell/api";
import { sevBadgeColorOf, severityNames } from "./severityNames";
import type { WorkItemInfo } from "./api.ado";
import { getProjectTag } from "./repoTags";
import { trackerBadgeSpec, trackerName } from "./TrackerBadge";
import { ListPanel } from "../../shell/kinds/ListPanel";
import type { CompactItemData, MetaItem } from "../../shell/CardItem";
import { TaskListSquareLtrRegular } from "@fluentui/react-icons";
import type { EmptyMessage } from "../../shared/EmptyState";
import { CodeSpans } from "../../shared/CodeSpans";
import { filterWorkItemsByType } from "./promptFilters";
import { filteredEmptyMessage, inForce } from "./filteredEmpty";
import { FOCUS_AXIS_LABEL } from "./focusFilterAxes";
import { cardForItem, cardsById } from "./cardForItem";
import { cardPath } from "./paths";

/** A tracker item's own moves, on no other record. Close and Resolve read like
 *  Complete and are not it: they close the item on the tracker, and nothing in
 *  ToolKit moves. */
const ISSUE_MOVES = defineRowMoves("issue", {
  makeCard: { word: "Make a card", icon: DocumentAddRegular },
  close: {
    word: "Close issue",
    icon: CheckmarkCircleRegular,
    differentMove: "It closes the issue on the tracker; nothing in ToolKit is completed or moved.",
  },
  resolve: {
    word: "Resolve work item",
    icon: CheckmarkCircleRegular,
    differentMove:
      "It resolves the work item on the tracker; nothing in ToolKit is completed or moved.",
  },
  pin: { word: "Pin on", icon: PinRegular },
  unpin: { word: "Unpin", icon: PinOffRegular },
});

function typeBadgeColor(type: string): "brand" | "informative" | "warning" | "success" {
  if (type === "Bug") return "warning";
  if (type === "Feature" || type === "Epic") return "brand";
  if (type === "Task") return "informative";
  return "informative";
}

/** The card chip's glyph: the icon the row menu's Open card wears (ROW.open). */
const OpenCardGlyph = ROW.open.icon;

/** The foot's create control, in the tracker's own words. It makes an item on
 *  the tracker, not a card, so it carries its word beside the + and never
 *  reads as Active Cards' bare + next to it. */
export const NEW_TRACKER_ITEM = {
  github: "New GitHub issue",
  ado: "New ADO item",
} as const;

/** The issue list's nouns, in the tracker's own words. */
function trackerWords(isGithub: boolean) {
  return isGithub
    ? {
        tracker: trackerName("github"),
        address: "repo",
        items: "GitHub issues",
        Items: "Issues",
        short: "issues",
        create: NEW_TRACKER_ITEM.github,
      }
    : {
        tracker: trackerName("ado"),
        address: "address",
        items: "ADO work items",
        Items: "Work items",
        short: "work items",
        create: NEW_TRACKER_ITEM.ado,
      };
}

/** The Issues' axes the browser applies to the list the agent answered. */
const BROWSER_AXES: (keyof IssueFilterChoice)[] = ["worker", "kind", "sev", "milestone"];

export function MyWork({
  filter = "",
  activeRepo = null,
  typeFilter = "All",
}: {
  filter?: string;
  activeRepo?: string | null;
  /** The filter drawer's type row: a card type, UNTYPED, or "All". */
  typeFilter?: string;
}) {
  // On a GitHub space this card IS the Issues tab ("Backlog" before): default
  // ALL -- "until I assign something we see nothing" was the pain -- with a
  // Mine toggle. On ADO nothing changes: assigned-to-me, as it always was.
  const navigate = useNavigate();
  const { data: env } = useGetEnvQuery();
  const isGithub = env?.tracker === "github";
  const sevNames = severityNames(env);
  // The Issues tab's filters live in the page's search-and-filters bar; this list
  // reads the same choices (useIssueChoices, from the address) and says them in
  // one line. Two axes the AGENT answers: which state gh lists, and whose --
  // open issues, assigned to anyone, until a chip is chosen. The search is
  // the address's too, read through useDeferredValue so a long list never
  // holds up the box.
  const issueChoices = useIssueChoices();
  const issueText = useDeferredValue(issueChoices.text);
  const listFilter = isGithub ? issueText : filter;
  const issueState = issueChoices.stored.state;
  const showAll = issueChoices.stored.assignee !== "me";
  const { data, isLoading, isFetching, error, refetch } = useGetWorkItemsQuery(
    isGithub ? issueChoices.queryArg : undefined,
  );
  // On Azure DevOps the state is the address's (focusChoices.ts), chosen in the page's
  // bar (Work state): Active until another is chosen. The Card lane is the cards' alone.
  const [stateFilter, setStateFilter] = useFocusChoice("workState");
  const activeState = stateFilter;
  // "Show all states": the bar's Work state to All states, through the same setter, so
  // its chip, its count and the address follow; the focus goes to the bar's Filters button.
  const showAllStates = () => {
    setStateFilter(ALL_VALUE);
    focusFilterButton();
  };
  const [dialogState, setDialogState] = useState<{
    open: boolean;
    tab: ActionDialogTab;
    workItemId: string;
    workItemType: string;
  }>({ open: false, tab: "create", workItemId: "", workItemType: "" });

  const [userRefetching, handleRefetch] = useUserRefetch(isFetching, refetch);

  const openDialog = (tab: ActionDialogTab, workItemId = "", workItemType = "") =>
    setDialogState({ open: true, tab, workItemId, workItemType });

  const closeDialog = () => setDialogState((s) => ({ ...s, open: false }));

  // The pin goes through the CLI like every write from the web:
  // POST /api/cmd/EditItem with -Pin / -Unpin. The mutation invalidates the
  // list, so the refetch is what moves the row; a refusal -- GitHub's fourth
  // pin among them -- comes back as the verb's own sentence.
  const [editWorkItem] = useEditWorkItemMutation();
  const [pinning, setPinning] = useState<number | null>(null);
  const [pinRefusal, setPinRefusal] = useState<{ id: number; result: CommandResponse } | null>(
    null,
  );
  const togglePin = async (item: WorkItemInfo) => {
    setPinning(item.id);
    setPinRefusal(null);
    try {
      const result = await editWorkItem({ id: item.id, pinned: !item.pinned }).unwrap();
      if (result.status !== "success") setPinRefusal({ id: item.id, result });
    } catch {
      setPinRefusal({
        id: item.id,
        result: {
          command: "EditItem",
          status: "error",
          exit_code: -1,
          output: null,
          error: "Could not reach the agent. The pin was not changed.",
          duration: 0,
        },
      });
    } finally {
      setPinning(null);
    }
  };

  const allItems = data?.items ?? [];
  // Which rows already have a card: the card list the app already holds (the
  // cached read Active Cards uses -- no new fetch), matched by id, and on a
  // GitHub Space by the issue's repo too (cardForItem.ts). A row with a card
  // says so, and its menu opens the card instead of offering to make one.
  const { data: statusData } = useGetStatusQuery();
  const cards = cardsById(statusData?.prompts);
  // A remembered worker or milestone the list no longer carries reads as all.
  const { choice: issueChoice } = effectiveIssueChoice(issueChoices.stored, allItems, sevNames);
  // On GitHub the list answers ITS OWN filters -- the drawer's Issues section
  // (labels, worker) and search over number, title and labels
  // (issueMatches). The shell's lane and repo filters are card filters
  // with no control on this tab, so they never reach it: a lane chosen on the
  // Board cannot silently empty the Issues. ADO keeps its rows as they were.
  // On Azure DevOps this is a Focus card, under the drawer's type row, and it
  // honours that row: a work item's type is read through the configured type
  // table (workItemCardType, promptFilters.ts) -- the table that types a card -- so "Bug" means
  // the same on every panel, and a chip with no work-item counterpart (Meeting)
  // leaves the list empty, in its filtered state.
  const configuredTypes = env?.cardTypes ?? [];
  const typeActive = !isGithub && typeFilter !== "All";
  const repoFiltered = activeRepo ? allItems.filter((i) => i.project === activeRepo) : allItems;
  const matchesWorkSearch = (i: WorkItemInfo) =>
    i.id.toString().includes(filter) || i.title.toLowerCase().includes(filter.toLowerCase());
  // The bar's filters this list honours, in its order, as the empty state names them.
  const workFilters = inForce<WorkItemInfo>(
    typeActive && {
      label: FOCUS_AXIS_LABEL.type,
      value: typeFilter,
      keeps: (i) => filterWorkItemsByType([i], typeFilter, configuredTypes).length > 0,
    },
    activeRepo && {
      label: FOCUS_AXIS_LABEL.project,
      value: activeRepo,
      keeps: (i) => i.project === activeRepo,
    },
    activeState !== ALL_VALUE && {
      label: FOCUS_AXIS_LABEL.workState,
      value: activeState,
      keeps: (i) => i.state === activeState,
    },
  );
  const searched = isGithub
    ? filterIssues(allItems, issueChoice).filter((i) => issueMatches(i, issueText))
    : (() => {
        const stateFiltered =
          activeState === "All"
            ? repoFiltered
            : repoFiltered.filter((i) => i.state === activeState);
        const filtered = typeActive
          ? filterWorkItemsByType(stateFiltered, typeFilter, configuredTypes)
          : stateFiltered;
        return filter ? filtered.filter(matchesWorkSearch) : filtered;
      })();
  // Narrowed in the browser: a list-side axis off its default, or words searched.
  const issuesNarrowed =
    isGithub &&
    (issueText.trim() !== "" ||
      BROWSER_AXES.some((axis) => issueChoice[axis] !== ISSUE_DEFAULTS[axis]));
  // Pinned rows first, within whatever the filters kept.
  const searchFiltered = isGithub ? pinnedFirst(searched) : searched;
  const workIcon = <TaskListSquareLtrRegular />;
  // Every state names the tracker and the thing, in the tracker's own words.
  const words = trackerWords(isGithub);
  const reading = isLoading || isFetching;
  // The agent answered, and what it says is that Azure DevOps did not: a
  // failed read, drawn as one, never as "nothing assigned to you". The
  // sentence is the agent's -- what to do next, with no tool output in it.
  // A GitHub Space states its own reasons, under its empty state, as before.
  const readFailed = !isGithub && data?.ok === false;
  const empty: EmptyMessage = error
    ? "status" in error && error.status === 503
      ? {
          icon: workIcon,
          tone: "unread",
          title: `${words.tracker} is not set up`,
          detail: `This Space has no ${words.address} to ask. Give it one in Settings.`,
        }
      : {
          icon: workIcon,
          tone: "unread",
          title: `Could not load the ${words.items}`,
          detail: `${words.tracker} did not answer. Nothing was read.`,
        }
    : readFailed
      ? {
          icon: workIcon,
          tone: "unread",
          title: `Could not load the ${words.items}`,
          // A command in the sentence is drawn as code, not as backticks.
          detail: data?.reason ? (
            <CodeSpans text={data.reason} />
          ) : (
            `${words.tracker} did not answer. Nothing was read.`
          ),
        }
      : // A stated reason beats an empty state -- see MyPRs.
        isGithub && showAll
        ? issueState === "open"
          ? {
              icon: workIcon,
              title: "No open GitHub issues",
              detail:
                data?.reason ?? "The repo's open issues show up here, ready to become a card.",
            }
          : {
              icon: workIcon,
              title: issueState === "closed" ? "No closed GitHub issues" : "No GitHub issues",
              detail: data?.reason ?? "The repo has not closed anything yet.",
            }
        : {
            icon: workIcon,
            title: `No ${words.items} assigned to you`,
            detail:
              data?.reason ??
              `${words.Items} assigned to you in ${words.tracker} show up here, ready to become a card.`,
          };
  // My Work's default view, emptied by nothing but its own default: says what is
  // filtered and offers the way back to every state.
  // Only when the state emptied it: a repo filter that emptied the list first
  // keeps the filter's own state.
  const activeDefaultEmpty =
    !isGithub &&
    stateFilter === WORK_DEFAULT_STATE &&
    !listFilter &&
    !typeActive &&
    repoFiltered.length > 0;
  const filteredEmpty: EmptyMessage | undefined =
    !error && allItems.length > 0 && activeDefaultEmpty
      ? {
          icon: workIcon,
          tone: "filtered",
          title: FOCUS_WORDS.work.emptyTitle,
          detail: FOCUS_WORDS.work.emptyDetail(repoFiltered.length),
          action: (
            <Button size="small" appearance="outline" onClick={showAllStates}>
              {FOCUS_WORDS.work.showAll}
            </Button>
          ),
        }
      : !error && allItems.length > 0
        ? {
            icon: workIcon,
            tone: "filtered",
            // The search, then each filter that hides a row (filteredEmpty.ts), as every
            // Focus panel says it.
            ...filteredEmptyMessage<WorkItemInfo>({
              // A GitHub Space's Issues tab names its search alone.
              noun: isGithub && !listFilter ? "GitHub issues" : words.short,
              search: listFilter,
              rows: allItems,
              matchesSearch: isGithub ? () => true : matchesWorkSearch,
              filters: isGithub ? [] : workFilters,
            }),
          }
        : undefined;

  // A tracker item, as a compact card item -- the list carries no description,
  // so the panel is compact and no item keeps an empty band: the title is text, the one exposed action
  // goes somewhere, the menu holds the rest. On a GitHub Space that action is
  // the reading room and github.com is in the menu, last; an Azure DevOps
  // Space has no reading room, so its item still opens the board.
  const toItem = (item: WorkItemInfo): CompactItemData => {
    const external = ROW.external.action({ detail: words.tracker, href: item.url });
    const card = cardForItem(cards, item.id, isGithub ? { url: item.url } : undefined);
    const pickUp = card
      ? ROW.open.action({ detail: "card", onClick: () => navigate(cardPath(card.file)) })
      : ISSUE_MOVES.makeCard.action({
          onClick: () => openDialog("create", String(item.id)),
        });
    // The row's record, worn beside its type: the shared badge, neutral, the
    // tracker chip's family, with the document Open card wears in the menu so
    // it does not read as a second type. The glyph is decorative; the word is "card".
    const cardChip: MetaItem | null = card
      ? {
          badge: {
            label: "card",
            glyph: <OpenCardGlyph />,
            appearance: "outline",
            color: "informative",
            title: `Has a card: ${card.file}`,
          },
        }
      : null;
    const close = (isGithub ? ISSUE_MOVES.close : ISSUE_MOVES.resolve).action({
      onClick: () => openDialog("resolve", String(item.id), item.type),
    });
    // The pin is the tracker's own, so the words name the tracker. What is
    // pinned can be unpinned from the same place, so a pin is never stuck.
    const pin = item.pinned
      ? ISSUE_MOVES.unpin.action({
          onClick: () => void togglePin(item),
          disabled: pinning !== null,
        })
      : ISSUE_MOVES.pin.action({
          detail: words.tracker,
          onClick: () => void togglePin(item),
          disabled: pinning !== null,
        });
    const project: MetaItem = {
      badge: {
        label: getProjectTag(item.project),
        appearance: "outline",
        color: "informative",
        title: item.project,
      },
    };
    // The chip grammar, worn as badges: where, what, how pressing.
    const meta: MetaItem[] = [];
    if (isGithub) {
      const where = trackerBadgeSpec("github");
      if (where) meta.push({ badge: where });
      meta.push({
        badge: {
          label: item.type === "Feature" ? "feat" : item.type.toLowerCase(),
          appearance: "outline",
          color: typeBadgeColor(item.type),
        },
      });
      if (cardChip) meta.push(cardChip);
      for (const l of (item.labels ?? []).filter((x) => sevNames.includes(x))) {
        meta.push({
          badge: { label: l, appearance: "outline", color: sevBadgeColorOf(l, sevNames) },
        });
      }
      // Who works it.
      if (item.worker) {
        meta.push({
          badge: { label: item.worker, color: "brand", title: `Worked by ${item.worker}` },
        });
      }
      // A closed item wears its state, as the reading room does.
      if (item.state === "closed") {
        meta.push({ badge: { label: item.closed ? `closed ${item.closed}` : "closed" } });
      }
      if (item.pinned) {
        meta.push({
          badge: { label: `Pinned on ${words.tracker}`, color: "brand", glyph: <PinRegular /> },
        });
      }
      meta.push({ text: `#${item.id}` }, project);
    } else {
      meta.push({
        badge: { label: item.type, appearance: "outline", color: typeBadgeColor(item.type) },
      });
      if (cardChip) meta.push(cardChip);
      meta.push({ text: `#${item.id}` }, { text: item.state }, project);
    }
    if (item.sprint) meta.push({ text: item.sprint });
    if (item.assignee) meta.push({ text: item.assignee });
    meta.push({ text: item.updated });
    return {
      id: `${item.project}-${item.id}`,
      title: item.title,
      meta,
      primary: isGithub
        ? ROW.open.action({
            detail: "the issue",
            onClick: () => navigate(`/issue/${item.id}?repo=${encodeURIComponent(item.project)}`),
          })
        : external,
      menu: isGithub ? [pickUp, close, pin, external] : [pickUp, close],
    };
  };

  return (
    <>
      <ListPanel
        title={isGithub ? (showAll ? "GitHub Issues" : "GitHub issues assigned to me") : "My Work"}
        icon={<CloudRegular />}
        density="compact"
        items={error ? [] : searchFiltered}
        item={toItem}
        empty={empty}
        filteredEmpty={filteredEmpty}
        loading={
          reading
            ? { label: isGithub ? "Fetching issues..." : "Fetching work items..." }
            : undefined
        }
        // Its filters are the page's bar: on a GitHub Space the Issues', on Azure DevOps
        // Focus's (the Work state). The foot of the Issues says what they are set to.
        refresh={{ onClick: handleRefetch, isFetching: userRefetching, disabled: isLoading }}
        // Nothing was read, so there is no count to show: the pill is left out
        // rather than reading 0 beside "Could not load".
        // On the Issues, a narrowed list says so: "11 of 154", the second number
        // what the agent's query returned.
        count={
          error || readFailed
            ? undefined
            : isGithub
              ? narrowedCount(searchFiltered.length, allItems.length, issuesNarrowed)
              : narrowedCount(
                  searchFiltered.length,
                  allItems.length,
                  searchFiltered.length < allItems.length,
                )
        }
        status={
          pinRefusal
            ? {
                tone: "error",
                text: commandResultMessage(
                  pinRefusal.result,
                  `The pin on #${pinRefusal.id} was not changed.`,
                ),
                onDismiss: () => setPinRefusal(null),
              }
            : undefined
        }
        footLeft={isGithub ? issueFilterSummary(issueChoice, issueText) : undefined}
        create={{
          label: words.create,
          onClick: () => openDialog("new-item"),
          labelled: true,
        }}
      />
      <ActionDialog
        open={dialogState.open}
        onClose={closeDialog}
        tab={dialogState.tab}
        initialWorkItemId={dialogState.workItemId}
        initialWorkItemType={dialogState.workItemType}
      />
    </>
  );
}
