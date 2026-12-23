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
 * Each add-on is a tile (#688; the shared tile, shared/Tile.tsx, #689): its icon, its name as the nav spells it, a line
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
import { useEffect, useRef, useState } from "react";
import type { ReactElement } from "react";
import { Subtitle2, Switch, makeStyles, mergeClasses, tokens } from "@fluentui/react-components";
import {
  ChatRegular,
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
import { Tile, TileGrid, tileSubId } from "../../shared/Tile";
import { useGetEnvQuery } from "../../shell/api";
import type { EnvStatus } from "../../shell/api";
import { useOpenSettings } from "../../shell/cards";
import { usePanelMinHeightClass } from "../../shell/kinds/panelMinHeight";
import { SHORT_PANEL_PROP } from "../../shell/panelHeight";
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

/** Team Agile switched on, held off by how the Space works: the line, and the whole sentence. */
const WAITS_SHORT = "Waits on how you work";
const WAITS_FULL = "Waits on how you work in this Space";

/** Team Agile where the Space's answer is `team` or `alone`: the line, and the whole sentence by answer. */
const HELD_SHORT = "Off in this Space";
const HELD_FULL: Record<string, string> = {
  alone: "Off in this Space, where you work alone",
  team: "Off in this Space, where you work as a team",
};

/** The card tooltip's addition while Team Agile is held off, by the Space's answer. */
const HELD_TIP_LEAD = "Team Agile runs only in a Space where you work with agents.";
const HELD_TIP_WHY: Record<string, string> = {
  alone: "You work alone in this Space, so it is off here.",
  team: "You work as a team in this Space, so it is off here.",
};

/**
 * Whether the Space's answer holds Team Agile off for good: anything but `agents`,
 * once it is an answer. A GitHub Space nobody has answered (`default`) is not held:
 * the switch is live and the module waits for the answer.
 */
export function heldOff(m: ToolkitModule, env: EnvStatus | undefined): boolean {
  const how = env?.howIWork;
  if (m.id !== "solitaireAgile" || !how || how.answer === "agents") return false;
  return !(how.tracker === "github" && how.source === "default");
}

/** What the card says while a switch's write runs and /env reads it back. */
export const RELOADING_LABEL = "Reloading the settings...";

/** What a switch is waiting on: the position it was sent to, once the write has answered. */
interface Inflight {
  id: string;
  value: boolean;
  /** false while the write runs; true once it succeeded and /env has not yet shown it. */
  saved: boolean;
}

const useStyles = makeStyles({
  grid: { marginTop: tokens.spacingVerticalS },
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
  const openSettings = useOpenSettings();
  const feature = m.feature as string;
  const name = tileName(m);
  const state = surfaceState(env, feature);
  const on = state === "on";
  const held = heldOff(m, env);
  const set = !held && switchValue(m, env);
  const mine = inflight?.id === m.id ? inflight : null;
  const tileId = `module-${m.id}`;

  const subtitle =
    refusal ??
    (on
      ? onLine(m, name, env)
      : held
        ? HELD_SHORT
        : set
          ? WAITS_SHORT
          : state === "off"
            ? NO_VERBS.has(m.id)
              ? "No tab"
              : "No tab, no verbs"
            : "Not configured · off until set");
  // What a screen reader hears and the tooltip shows: the subtitle, whole where the line is short.
  const described =
    subtitle === WAITS_SHORT
      ? WAITS_FULL
      : subtitle === HELD_SHORT
        ? (HELD_FULL[env?.howIWork?.answer ?? ""] ?? HELD_SHORT)
        : subtitle;
  return (
    <Tile
      id={tileId}
      title={name}
      nameBefore="Open "
      nameAfter=" settings"
      subtitle={subtitle}
      described={described}
      icon={ICONS[m.id] ?? <PuzzlePieceRegular />}
      iconOn={on}
      tone={refusal ? "danger" : "default"}
      onOpen={() => openSettings(`features.${feature}`)}
      data={{ "data-module-tile": m.id, "data-state": state }}
      corner={
        <Switch
          aria-label={name}
          aria-describedby={tileSubId(tileId)}
          checked={mine ? mine.value : set}
          disabled={inflight !== null || held}
          onChange={(_e, d) => {
            if (!held) onChange(m, d.checked);
          }}
        />
      }
    />
  );
}

export function ModulesCard({ className }: { className?: string }) {
  const styles = useStyles();
  // A short panel: half a row tall, stacked with the other short panels.
  const minHeight = usePanelMinHeightClass("stat");
  const { data: env, isLoading } = useGetEnvQuery();
  const [writeConfig] = useWriteConfigMutation();
  // One write at a time: two `Config -Set` runs would race on one file. The
  // refusal is the one tile's, until the next change.
  const [inflight, setInflight] = useState<Inflight | null>(null);
  const [refused, setRefused] = useState<{ id: string; text: string } | null>(null);
  const opt = modules.filter((m) => m.feature);
  // While a write runs and until /env has read it back, the grid gives way to the
  // panel's loading body at the height the grid had, so the card keeps its box.
  // The grid unmounts, so focus goes back to the switch that was flipped.
  const gridRef = useRef<HTMLDivElement>(null);
  const [heldHeight, setHeldHeight] = useState<number | undefined>(undefined);
  const [refocus, setRefocus] = useState<string | null>(null);
  const reloading = inflight !== null;
  useEffect(() => {
    if (reloading || isLoading || refocus === null) return;
    const sw = document.querySelector<HTMLInputElement>(
      `[data-module-tile="${refocus}"] input[role="switch"]`,
    );
    sw?.focus();
    setRefocus(null);
  }, [reloading, isLoading, refocus]);

  // A saved write holds the switch at its new position until /env says so too
  // (the refetch is slow); then it lets go. Adjusted in render, not in an effect.
  const held = inflight?.saved ? opt.find((m) => m.id === inflight.id) : undefined;
  if (inflight?.saved && (!held || switchValue(held, env) === inflight.value)) setInflight(null);

  async function change(m: ToolkitModule, next: boolean) {
    const grid = gridRef.current;
    if (grid) {
      const margin = parseFloat(getComputedStyle(grid).marginTop) || 0;
      setHeldHeight(grid.getBoundingClientRect().height + margin);
    }
    setRefocus(m.id);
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

  const heldAnswer = opt.some((m) => heldOff(m, env)) ? (env?.howIWork?.answer ?? "") : "";
  const tip = "Add-ons for ToolKit. Off means absent: no tab, no verb, nothing fetched.";
  const onCount = opt.filter((m) => surfaceState(env, m.feature as string) === "on").length;
  return (
    <PanelFrame
      className={mergeClasses(className, minHeight)}
      loading={isLoading || reloading}
      loadingLabel={reloading ? RELOADING_LABEL : "Reading the add-ons..."}
      loadingHeight={reloading ? heldHeight : undefined}
      loadingAnnounced={reloading}
      headerLeft={
        <>
          <Subtitle2>Modules</Subtitle2>
          {/* What the panel holds is said behind the info icon, never in its body or foot. */}
          <InfoTip
            label="About Modules"
            content={
              heldAnswer
                ? [tip, HELD_TIP_LEAD, HELD_TIP_WHY[heldAnswer]].filter(Boolean).join(" ")
                : tip
            }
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
        <TileGrid className={styles.grid} ref={gridRef}>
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
        </TileGrid>
      }
    />
  );
}

ModulesCard[SHORT_PANEL_PROP] = true;
