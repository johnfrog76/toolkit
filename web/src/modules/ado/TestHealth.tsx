import { useMemo } from "react";
import {
  BeakerRegular,
  CheckmarkCircleRegular,
  DismissCircleRegular,
  PlayRegular,
  WarningRegular,
} from "@fluentui/react-icons";
import { useGetTestHistoryQuery, useRunCommandMutation } from "./api.ado";
import type { TestDay } from "./api.ado";

type TestSuite = TestDay["suites"][number];
import { halfTiles } from "./testHalves";
import { TestHealthChart } from "./TestHealthChart";
import { formatRatio } from "../../shared/formatCount";
import type { EmptyMessage } from "../../shared/EmptyState";
import type { LineItemData } from "../../shell/CardItem";
import { ListPanel } from "../../shell/kinds/ListPanel";
import type { ChipSpec } from "../../shell/kinds/ListPanel";

// Test Health: the last run's suites, one line each, paged like the Log's
// entries, failing suites first -- the last run as the lead's tag, the run's
// verdict and the machine's three halves as its chips, and the days as its
// chart. The foot is the pager alone.

function formatLastRun(timestamp: string | null): string {
  if (!timestamp) return "never";
  const d = new Date(timestamp);
  const now = new Date();
  const diffDays = Math.floor((now.getTime() - d.getTime()) / 86400000);
  const timeStr = d.toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });
  if (diffDays === 0) return `${timeStr} today`;
  if (diffDays === 1) return `${timeStr} yesterday`;
  return `${diffDays}d ago`;
}

function suiteItem(s: TestSuite): LineItemData {
  const pass = s.result === "pass";
  const warn = s.result === "warn";
  return {
    id: s.suite,
    badgeFirst: true,
    title: s.suite,
    description: s.description || undefined,
    meta: [{ text: formatRatio(s.passed, s.total), mono: true }],
    badges: [
      {
        label: pass ? "Pass" : warn ? "Skip" : "Fail",
        color: pass ? "success" : warn ? "warning" : "danger",
        appearance: "filled",
        glyph: pass ? (
          <CheckmarkCircleRegular />
        ) : warn ? (
          <WarningRegular />
        ) : (
          <DismissCircleRegular />
        ),
      },
    ],
  };
}

export function TestHealth() {
  const { data, isLoading, isError, isFetching, refetch } = useGetTestHistoryQuery();
  const [runCommand, { isLoading: isRunning }] = useRunCommandMutation();
  const halves = useMemo(() => halfTiles(data), [data]);

  const latestDay = data?.days.length ? data.days[data.days.length - 1] : null;
  const hasData = !!data && data.days.length > 0;
  const anyFail = latestDay?.suites.some((s) => s.result === "fail") ?? false;
  const anyWarn = latestDay?.suites.some((s) => s.result === "warn") ?? false;

  const handleRunNow = async () => {
    try {
      await runCommand({ name: "TestToolkit" }).unwrap();
    } catch {
      // The run's outcome is the history it writes: read it again either way.
    }
    refetch();
  };

  const empty: EmptyMessage = isError
    ? {
        icon: <BeakerRegular />,
        tone: "unread",
        title: "Could not load the test history",
        detail: "The agent did not answer. Nothing was read.",
      }
    : !hasData
      ? {
          icon: <BeakerRegular />,
          title: "No test runs recorded yet",
          detail:
            "Press Run above, or run the Toolkit's tests from a terminal. Each run lands here.",
        }
      : { icon: <BeakerRegular />, title: "The last run recorded no suites." };

  // The chips: Passed, then the machine's three halves, then the streak. A
  // half or a run with failures says its count in the failure colour, and a
  // failed run ends the streak.
  const percent = (passed: number, total: number) =>
    `${total > 0 ? Math.floor((passed / total) * 100) : 0}%`;
  const failedTests = latestDay ? Math.max(0, latestDay.total - latestDay.passed) : 0;
  const chips: ChipSpec[] = [
    {
      id: "passed",
      label: "Passed",
      value: percent(latestDay?.passed ?? 0, latestDay?.total ?? 0),
      failures: anyFail ? Math.max(1, failedTests) : 0,
      tone: anyWarn ? "warn" : "pass",
    },
    ...halves.map((h) => ({
      id: h.half,
      label: h.label,
      value: h.tone === "skip" ? "skipped" : percent(h.passed, h.passed + h.failed),
      failures: h.tone === "fail" ? Math.max(1, h.failed) : h.failed,
      tone:
        h.tone === "skip" ? ("warn" as const) : h.tone === "pass" ? ("pass" as const) : undefined,
      detail: h.detail,
    })),
    {
      id: "streak",
      label: "Day streak",
      value: String(anyFail ? 0 : (data?.streak ?? 0)),
    },
  ];

  // The machine and the time, and no Space: the suites test the package, so a run is
  // the same run whichever Space is active, and the run log records none for it.
  const tag = hasData
    ? `Last run · ${data.machine ?? "—"} | ${formatLastRun(data.last_run ?? null)}`
    : undefined;

  // Failing suites first, then the rest in the order the run gave them.
  const suites = useMemo(() => {
    const all = latestDay?.suites ?? [];
    return [...all.filter((s) => s.result === "fail"), ...all.filter((s) => s.result !== "fail")];
  }, [latestDay]);

  return (
    <ListPanel
      title="Test Health"
      icon={<BeakerRegular />}
      info="The Toolkit's tests on this machine: the last run's suites, and a bar for each day."
      items={hasData && latestDay ? suites : []}
      density="line"
      item={suiteItem}
      empty={empty}
      lead={
        hasData && data
          ? {
              tag,
              chips,
              chart: { label: "Tests by day", chart: <TestHealthChart days={data.days} /> },
            }
          : undefined
      }
      action={{
        label: "Run",
        glyph: <PlayRegular />,
        onClick: () => void handleRunNow(),
        disabled: isRunning,
        title: "Run all of the Toolkit's tests on this machine now",
      }}
      refresh={{ onClick: refetch, isFetching }}
      count={latestDay ? latestDay.suites.length : undefined}
      countLabel={latestDay ? `${latestDay.suites.length} suites` : undefined}
      loading={isLoading ? { label: "Loading test history..." } : undefined}
    />
  );
}
