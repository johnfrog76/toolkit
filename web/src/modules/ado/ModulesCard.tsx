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
import type { CardContext, ToolkitModule } from "../../shell/registry";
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

/** The tab a module's nav entry sits under when its own `hidden` rule says it has no tab. */
const LIVES_UNDER: Partial<Record<ToolkitModule["id"], string>> = {
  deck: "Growth",
  communication: "Organize",
};

/** Modules that contribute no verbs: their off line says only that there is no tab. */
const NO_VERBS = new Set<ToolkitModule["id"]>(["deck", "lounge"]);

/** Where the add-on shows up when it is on, from the nav's own `hidden` rule: no second copy of it. */
function onLine(m: ToolkitModule, name: string, env: EnvStatus | undefined): string {
  const entry = m.nav?.[0];
  const under = entry?.hidden?.({ env } as CardContext)
    ? (LIVES_UNDER[m.id] ?? "another tab")
    : null;
  return under ? `${name}, under ${under}` : `${name} tab`;
}

/** The width the switch's box takes. The title's reserve is this same number, so a title never runs under it. */
const SWITCH_BOX_PX = 64;

/** Team Agile switched on, held off by how the Space works: the line, and the whole sentence. */
const WAITS_SHORT = "Waits on how you work";
const WAITS_FULL = "Waits on how you work in this Space";

/** What a switch is waiting on: the position it was sent to, once the write has answered. */
interface Inflight {
  id: string;
  value: boolean;
  /** false while the write runs; true once it succeeded and /env has not yet shown it. */
  saved: boolean;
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
    paddingRight: `${SWITCH_BOX_PX}px`,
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
  // The subtitle in full for assistive tech: present, not drawn.
  described: {
    position: "absolute",
    width: "1px",
    height: "1px",
    overflow: "hidden",
    clipPath: "inset(50%)",
    whiteSpace: "nowrap",
  },
  chevron: {
    flexShrink: 0,
    fontSize: "16px",
    color: tokens.colorNeutralForeground3,
    transitionProperty: "transform, color",
    transitionDuration: tokens.durationFast,
  },
  // 44 px tall hit area at the tile's top-right, centred on the title row: the row is the 28 px
  // icon below the tile's top padding, so its centre is the padding plus 14 px, and the box's
  // centre (22 px) sits there.
  switchBox: {
    position: "absolute",
    top: `calc(${tokens.spacingVerticalM} - 8px)`,
    right: 0,
    width: `${SWITCH_BOX_PX}px`,
    height: "44px",
    display: "flex",
    alignItems: "center",
    justifyContent: "center",
  },
});

/**
 * The flag as the person set it. /env's `features.solitaireAgile` is the RESOLVED answer,
 * false unless the Space's how-I-work answer is `agents`, so its switch reads
 * `howIWork.switch` -- the same source the Settings drawer reads.
 */
function switchValue(m: ToolkitModule, env: EnvStatus | undefined): boolean {
  if (m.id === "solitaireAgile" && env?.howIWork) return env.howIWork.switch === true;
  return surfaceState(env, m.feature as string) === "on";
}

function ModuleTile({
  m,
  env,
  inflight,
  refusal,
  onChange,
}: {
  m: ToolkitModule;
  env: EnvStatus | undefined;
  inflight: Inflight | null;
  refusal: string | null;
  onChange: (m: ToolkitModule, next: boolean) => void;
}) {
  const styles = useStyles();
  const openSettings = useOpenSettings();
  const feature = m.feature as string;
  const name = tileName(m);
  const state = surfaceState(env, feature);
  const on = state === "on";
  const set = switchValue(m, env);
  const mine = inflight?.id === m.id ? inflight : null;
  const subId = `module-tile-sub-${m.id}`;

  const subtitle =
    refusal ??
    (on
      ? onLine(m, name, env)
      : set
        ? WAITS_SHORT
        : state === "off"
          ? NO_VERBS.has(m.id)
            ? "No tab"
            : "No tab, no verbs"
          : "Not configured · off until set");
  // What a screen reader hears and the tooltip shows: the subtitle, whole where the line is short.
  const described = subtitle === WAITS_SHORT ? WAITS_FULL : subtitle;
  return (
    <div className={styles.tile} data-module-tile={m.id} data-state={state}>
      {/* The button is named by what it shows -- its title -- with "Open" and "settings" said but not
          drawn, so the name holds the visible text (WCAG 2.5.3, the smoke's label-content-name-mismatch). */}
      <button
        type="button"
        className={styles.open}
        aria-describedby={subId}
        onClick={() => openSettings(`features.${feature}`)}
      >
        <span className={styles.described}>Open </span>
        <span className={styles.titleRow}>
          <span
            className={mergeClasses(styles.icon, on ? styles.iconOn : styles.iconOff)}
            aria-hidden
          >
            {ICONS[m.id] ?? <PuzzlePieceRegular />}
          </span>
          <span className={styles.title}>{name}</span>
        </span>
        <span className={styles.described}> settings</span>
        <span className={styles.subLine}>
          <Caption1 className={styles.sub} title={described} aria-hidden>
            {subtitle}
          </Caption1>
          <ChevronRightRegular className={styles.chevron} data-tile-chevron aria-hidden />
        </span>
      </button>
      {/* The description lives beside the button, not in it, so it is not part of the name. */}
      <span id={subId} className={styles.described} aria-live="polite">
        {described}
      </span>
      <span className={styles.switchBox}>
        <Switch
          aria-label={name}
          aria-describedby={subId}
          checked={mine ? mine.value : set}
          disabled={inflight !== null}
          onChange={(_e, d) => onChange(m, d.checked)}
        />
      </span>
    </div>
  );
}

export function ModulesCard({ className }: { className?: string }) {
  const styles = useStyles();
  const { data: env, isLoading } = useGetEnvQuery();
  const [writeConfig] = useWriteConfigMutation();
  // One write at a time: two `Config -Set` runs would race on one file. The
  // refusal is the one tile's, until the next change.
  const [inflight, setInflight] = useState<Inflight | null>(null);
  const [refused, setRefused] = useState<{ id: string; text: string } | null>(null);
  const opt = modules.filter((m) => m.feature);

  // A saved write holds the switch at its new position until /env says so too
  // (the refetch is slow); then it lets go. Adjusted in render, not in an effect.
  const held = inflight?.saved ? opt.find((m) => m.id === inflight.id) : undefined;
  if (inflight?.saved && (!held || switchValue(held, env) === inflight.value)) setInflight(null);

  async function change(m: ToolkitModule, next: boolean) {
    setRefused(null);
    setInflight({ id: m.id, value: next, saved: false });
    try {
      const reply = await writeConfig({
        set: { [`features.${m.feature}`]: next },
        unset: [],
      }).unwrap();
      if (reply.result.status === "success") {
        setInflight({ id: m.id, value: next, saved: true });
        return;
      }
      setRefused({
        id: m.id,
        text: reply.result.error || reply.result.output || "Config -Set refused.",
      });
    } catch {
      setRefused({ id: m.id, text: "The agent did not answer -- nothing was set." });
    }
    setInflight(null);
  }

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
            <ModuleTile
              key={m.id}
              m={m}
              env={env}
              inflight={inflight}
              refusal={refused?.id === m.id ? refused.text : null}
              onChange={(mod, next) => void change(mod, next)}
            />
          ))}
        </div>
      }
    />
  );
}
