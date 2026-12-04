/**
 * Modules -- the add-ons for ToolKit, and what each one's state is
 * (the owner: "new section called Modules (add-ons for ToolKit)";
 * these rows lived at the foot of the Environment card until then).
 *
 * Off means absent -- a module whose flag is false contributes no route, no
 * nav entry and no card -- but absent must not mean unmentionable: a machine
 * has to be able to say what it is not doing, which is the CLI's `Opt in by
 * configuration` block and this card (AGENTS.md, "Opt in by configuration").
 *
 * Each add-on is a tile (#688): its icon, its name as the nav spells it, a line
 * on where it shows up, and a switch that writes `features.<id>` through the
 * one config writer. The tile's body opens Settings at the flag.
 *
 * The list is the registry's own: every module that declares a `feature` is
 * opt in, so one added tomorrow appears here with no edit. The nav shortcuts,
 * the other opt-in surface, are a CLI thing -- a shell `cd` has no web form --
 * so they are named by `tkEnv`, not here.
 *
 * `off` and `not configured` are different answers: the flag resolved false,
 * or nothing has been set anywhere. /env reports the merged block, so a key
 * that is present and false is `off` and a key nobody has written is `not
 * configured`.
 */
import { useState } from "react";
import type { ReactElement } from "react";
import {
  Caption1,
  Subtitle2,
  Switch,
  makeStyles,
  mergeClasses,
  tokens,
} from "@fluentui/react-components";
import {
  ChatRegular,
  ChevronRightRegular,
  DrinkCoffeeRegular,
  LeafOneRegular,
  PeopleRegular,
  PuzzlePieceRegular,
  SlideTextRegular,
  TaskListLtrRegular,
} from "@fluentui/react-icons";
import { CountChip } from "../../shared/CountChip";
import { InfoTip } from "../../shared/InfoTip";
import { PanelFrame } from "../../shared/PanelFrame";
import { useGetEnvQuery } from "../../shell/api";
import type { EnvStatus } from "../../shell/api";
import { useOpenSettings } from "../../shell/cards";
import { modules } from "../../shell/registry";
import type { ToolkitModule } from "../../shell/registry";
import { useWriteConfigMutation } from "./api.ado";

export function surfaceState(env: EnvStatus | undefined, feature: string): string {
  const features = env?.features;
  if (!features || !(feature in features)) return "not configured";
  return features[feature] ? "on" : "off";
}

/** The nearest Fluent icon for each add-on; a module added later gets the puzzle piece. */
const ICONS: Partial<Record<ToolkitModule["id"], ReactElement>> = {
  growth: <LeafOneRegular />,
  communication: <ChatRegular />,
  deck: <SlideTextRegular />,
  organize: <TaskListLtrRegular />,
  solitaireAgile: <PeopleRegular />,
  lounge: <DrinkCoffeeRegular />,
};

/** A tile is named as the nav names it -- the config id stays in config and the CLI. */
function tileName(m: ToolkitModule): string {
  return m.nav?.[0]?.label ?? `${m.id.charAt(0).toUpperCase()}${m.id.slice(1)}`;
}

/** Where the add-on shows up when it is on. The deck has no tab of its own under Growth. */
function onLine(m: ToolkitModule, name: string): string {
  return m.id === "deck" ? `${name}, under Growth` : `${name} tab`;
}

const useStyles = makeStyles({
  grid: {
    display: "grid",
    gridTemplateColumns: "repeat(2, minmax(0, 1fr))",
    gap: tokens.spacingVerticalM,
    marginTop: tokens.spacingVerticalS,
  },
  tile: {
    position: "relative",
    minWidth: 0,
    backgroundColor: tokens.colorNeutralBackground1,
    border: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke2}`,
    borderRadius: tokens.borderRadiusLarge,
    ":hover": {
      borderTopColor: tokens.colorNeutralStroke1Hover,
      borderRightColor: tokens.colorNeutralStroke1Hover,
      borderBottomColor: tokens.colorNeutralStroke1Hover,
      borderLeftColor: tokens.colorNeutralStroke1Hover,
    },
  },
  // The tile's body: one real button over the whole tile, room kept on the
  // right for the switch, which is a sibling and never inside it.
  open: {
    display: "flex",
    flexDirection: "column",
    alignItems: "stretch",
    rowGap: tokens.spacingVerticalXS,
    width: "100%",
    minWidth: 0,
    boxSizing: "border-box",
    textAlign: "left",
    cursor: "pointer",
    color: tokens.colorNeutralForeground1,
    backgroundColor: "transparent",
    borderRadius: tokens.borderRadiusLarge,
    fontFamily: "inherit",
    padding: tokens.spacingVerticalM,
    paddingRight: tokens.spacingHorizontalXXXL,
    borderTopStyle: "none",
    borderRightStyle: "none",
    borderBottomStyle: "none",
    borderLeftStyle: "none",
    ":focus-visible": { outline: `2px solid ${tokens.colorBrandStroke1}`, outlineOffset: "-2px" },
    "&:hover [data-tile-chevron]": {
      color: tokens.colorNeutralForeground2,
      transform: "translateX(2px)",
    },
  },
  titleRow: {
    display: "flex",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalS,
    minWidth: 0,
  },
  icon: {
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    width: "28px",
    height: "28px",
    flexShrink: 0,
    fontSize: "18px",
    borderRadius: tokens.borderRadiusMedium,
  },
  iconOn: {
    backgroundColor: tokens.colorBrandBackground2,
    color: tokens.colorBrandForeground1,
  },
  // Off and not configured read alike, and plainly: neutral, never a danger colour.
  iconOff: {
    backgroundColor: tokens.colorNeutralBackground3,
    color: tokens.colorNeutralForeground3,
  },
  title: {
    fontWeight: tokens.fontWeightSemibold,
    fontSize: tokens.fontSizeBase300,
    overflow: "hidden",
    textOverflow: "ellipsis",
    whiteSpace: "nowrap",
    minWidth: 0,
  },
  subLine: {
    display: "flex",
    alignItems: "center",
    columnGap: tokens.spacingHorizontalXS,
    minWidth: 0,
  },
  sub: {
    color: tokens.colorNeutralForeground3,
    overflow: "hidden",
    textOverflow: "ellipsis",
    whiteSpace: "nowrap",
    flexGrow: 1,
    minWidth: 0,
  },
  chevron: {
    flexShrink: 0,
    fontSize: "16px",
    color: tokens.colorNeutralForeground3,
    transitionProperty: "transform, color",
    transitionDuration: tokens.durationFast,
  },
  // 44 x 44 hit area pinned to the tile's top-right corner.
  switchBox: {
    position: "absolute",
    top: 0,
    right: 0,
    width: "44px",
    height: "44px",
    display: "flex",
    alignItems: "center",
    justifyContent: "center",
  },
});

function ModuleTile({ m, env }: { m: ToolkitModule; env: EnvStatus | undefined }) {
  const styles = useStyles();
  const openSettings = useOpenSettings();
  const [writeConfig] = useWriteConfigMutation();
  // The position the write is taking the switch to, while it runs; and the
  // sentence of a refusal, until the next change.
  const [pending, setPending] = useState<boolean | null>(null);
  const [refusal, setRefusal] = useState<string | null>(null);
  const feature = m.feature as string;
  const name = tileName(m);
  const state = surfaceState(env, feature);
  const on = state === "on";

  async function change(next: boolean) {
    setRefusal(null);
    setPending(next);
    try {
      const reply = await writeConfig({
        set: { [`features.${feature}`]: next },
        unset: [],
      }).unwrap();
      if (reply.result.status !== "success") {
        setRefusal(reply.result.error || reply.result.output || "Config -Set refused.");
      }
    } catch {
      setRefusal("The agent did not answer -- nothing was set.");
    } finally {
      setPending(null);
    }
  }

  const subtitle =
    refusal ??
    (on
      ? onLine(m, name)
      : state === "off"
        ? "No tab, no verbs"
        : "Not configured · off until set");
  return (
    <div className={styles.tile} data-module-tile={m.id} data-state={state}>
      <button
        type="button"
        className={styles.open}
        aria-label={`Open ${name} settings`}
        onClick={() => openSettings(`features.${feature}`)}
      >
        <span className={styles.titleRow}>
          <span
            className={mergeClasses(styles.icon, on ? styles.iconOn : styles.iconOff)}
            aria-hidden
          >
            {ICONS[m.id] ?? <PuzzlePieceRegular />}
          </span>
          <span className={styles.title}>{name}</span>
        </span>
        <span className={styles.subLine}>
          <Caption1 className={styles.sub} title={subtitle}>
            {subtitle}
          </Caption1>
          <ChevronRightRegular className={styles.chevron} data-tile-chevron aria-hidden />
        </span>
      </button>
      <span className={styles.switchBox}>
        <Switch
          aria-label={name}
          checked={pending ?? on}
          disabled={pending !== null}
          onChange={(_e, d) => void change(d.checked)}
        />
      </span>
    </div>
  );
}

export function ModulesCard({ className }: { className?: string }) {
  const styles = useStyles();
  const { data: env, isLoading } = useGetEnvQuery();
  const opt = modules.filter((m) => m.feature);
  const onCount = opt.filter((m) => surfaceState(env, m.feature as string) === "on").length;
  return (
    <PanelFrame
      className={className}
      loading={isLoading}
      loadingLabel="Reading the add-ons..."
      headerLeft={
        <>
          <Subtitle2>Modules</Subtitle2>
          {/* What the panel holds is said behind the info icon, never in its body or foot. */}
          <InfoTip
            label="About Modules"
            content="Add-ons for ToolKit. Off means absent: no tab, no verb, nothing fetched."
          />
        </>
      }
      headerRight={
        <CountChip
          count={`${onCount} of ${opt.length} on`}
          label={`${onCount} of ${opt.length} modules on`}
        />
      }
      body={
        <div className={styles.grid}>
          {opt.map((m) => (
            <ModuleTile key={m.id} m={m} env={env} />
          ))}
        </div>
      }
    />
  );
}
