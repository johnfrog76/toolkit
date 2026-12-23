/**
 * Environment -- the machine's story, in the tile family the Modules panel drew
 * first (#688, #689; shared/Tile.tsx):
 *
 *   - one summary card for the checks that can fail -- all pass, or the failure
 *     named in its own words and how many pass -- whose `›` expands the checks
 *     in place, the panel keeping its height and its body scrolling;
 *   - one muted line of information under it: the Spaces and the active cards,
 *     never counted and never coloured;
 *   - a failing check's card at the top: the setting card that owns it, moved
 *     out of the grid, or a card of the check's own -- the one place the error
 *     colour is used, except the tracker's: a tracker that did not answer or
 *     refused the sign-in is a warning, its dot the warning colour and its line
 *     plain (cardTone, envCards.ts);
 *   - the setting cards in the shared grid, each body a button into Settings;
 *   - Store sync and Teams messages as two grouped cards;
 *   - the runtime line as the foot.
 *
 * What is a check is the agent's (`info` on a row, envCards.ts), so the count
 * is the data's. The add-ons' rows are ModulesCard's.
 */
import { useRef, useState } from "react";
import type { CSSProperties, ReactNode } from "react";
import {
  Badge,
  Caption1,
  Subtitle2,
  Tooltip,
  makeStyles,
  mergeClasses,
  tokens,
} from "@fluentui/react-components";
import { CheckmarkRegular, PlugDisconnectedRegular } from "@fluentui/react-icons";
import { usePanelMinHeightClass } from "../../shell/kinds/panelMinHeight";
import { PanelFrame } from "../../shared/PanelFrame";
import { RefreshButton } from "../../shared/RefreshButton";
import { HairlineDivider } from "../../shared/HairlineDivider";
import { Tile, TileGrid } from "../../shared/Tile";
import { thinScrollbar } from "../../shared/thinScrollbar";
import { useGetEnvQuery, useRefreshEnvMutation } from "../../shell/api";
import type { EnvCheck, EnvStatus } from "../../shell/api";
import { useOpenSettings } from "../../shell/cards";
import { uptimeWords } from "../../shared/uptime";
import { EmptyState } from "../../shared/EmptyState";
import { DocLink } from "../../shared/DocLink";
import { resolveLink } from "../../shared/docLinks";
import { checkLabel, envPill } from "./envBadge";
import {
  BRIDGE_HOST_OPENS,
  SETTING_CARDS,
  bridgeHostLine,
  cardTone,
  envHealth,
  hubFolderLine,
  identityLine,
  lineWords,
  STORE_SYNC_CHECK,
  settingForCheck,
  shownDetail,
  SIGN_IN_HELP_LABEL,
  signInHelp,
  spaceInfoLine,
  trackerLine,
} from "./envCards";
import type { EnvCardId, PromotedCard } from "./envCards";
import { HubSyncRow } from "./HubSyncRow";
import { lazyPart } from "../../shell/lazy";
import { TextLink } from "../../shared/TextLink";
import type { EnvWithCommunication } from "../communication/api.communication";

// The communication module's card is a chunk fetched when first drawn, and only
// drawn where /env carries the module's block (the agent adds it only with the
// flag on), so a flag-off install ships and fetches nothing of it.
const EnvRecipients = lazyPart(
  () => import("../communication/EnvRecipients"),
  (m) => m.EnvRecipients,
);

/** The id of the expanded checks, for the summary's aria-controls. */
const CHECKS_LIST_ID = "env-checks-list";

/** How far outside a tile Fluent's focus ring reaches, kept clear inside the scrolling body. */
const FOCUS_RING_ROOM = "2px";

const useStyles = makeStyles({
  // Everything above the foot. It takes the room the panel gives its body;
  // while the checks are open it is pinned at the height it had and scrolls,
  // so opening them never changes the panel's height (the Log's rule, #711).
  body: {
    display: "flex",
    flexDirection: "column",
    rowGap: tokens.spacingVerticalM,
    flexGrow: 1,
    minHeight: 0,
    // Room for a focused tile's ring, which Fluent draws 2px outside it: pinned, the body
    // scrolls and would clip the ring's top and sides. The padding is taken back from the
    // margins, so the tiles sit where they would without it, and the pinned height (a
    // border-box measure) holds.
    boxSizing: "border-box",
    paddingTop: FOCUS_RING_ROOM,
    paddingInline: FOCUS_RING_ROOM,
    marginTop: `calc(${tokens.spacingVerticalS} - ${FOCUS_RING_ROOM})`,
    marginInline: `calc(-1 * ${FOCUS_RING_ROOM})`,
    ...thinScrollbar,
  },
  // The round status mark: a check when all pass, `!` when any fails.
  mark: {
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    width: "22px",
    height: "22px",
    borderRadius: tokens.borderRadiusCircular,
    color: tokens.colorNeutralForegroundStaticInverted,
    fontWeight: tokens.fontWeightBold,
    fontSize: tokens.fontSizeBase200,
  },
  markPass: { backgroundColor: tokens.colorStatusSuccessBackground3 },
  markFail: { backgroundColor: tokens.colorStatusDangerBackground3 },
  // A warning (the tracker did not answer, or refused the sign-in): the warning colour,
  // held to 3:1 on the tile's worst point in every theme (themeList.ts, "A WARNING"),
  // its `!` in the inverted text colour, which holds 3:1 on it in both modes.
  markWarning: {
    backgroundColor: tokens.colorStatusWarningForeground1,
    color: tokens.colorNeutralForegroundInverted,
  },
  // A failing card's dot, beside its title.
  dot: {
    display: "inline-block",
    width: "8px",
    height: "8px",
    borderRadius: tokens.borderRadiusCircular,
    backgroundColor: tokens.colorStatusDangerBackground3,
  },
  dotWarning: { backgroundColor: tokens.colorStatusWarningForeground1 },
  info: {
    color: tokens.colorNeutralForeground3,
    marginTop: `calc(0px - ${tokens.spacingVerticalXS})`,
  },
  promoted: {
    display: "flex",
    flexDirection: "column",
    rowGap: tokens.spacingVerticalM,
  },
  checks: {
    listStyleType: "none",
    margin: 0,
    padding: 0,
    display: "flex",
    flexDirection: "column",
    rowGap: tokens.spacingVerticalXS,
  },
  check: {
    display: "grid",
    gridTemplateColumns: "16px minmax(0, auto) minmax(0, 1fr)",
    columnGap: tokens.spacingHorizontalS,
    alignItems: "baseline",
  },
  checkLabel: { fontWeight: tokens.fontWeightSemibold },
  checkDetail: {
    color: tokens.colorNeutralForeground3,
    overflowWrap: "anywhere",
  },
  // Present for assistive tech, not drawn.
  hidden: {
    position: "absolute",
    width: "1px",
    height: "1px",
    overflow: "hidden",
    clipPath: "inset(50%)",
    whiteSpace: "nowrap",
  },
  foot: {
    display: "flex",
    gap: tokens.spacingHorizontalM,
    flexWrap: "wrap",
    color: tokens.colorNeutralForeground3,
  },
});

/** The checks, opened in place under the summary: each one's mark, name and sentence. No colour: the words say it. */
function CheckList({ env, rows }: { env: EnvStatus; rows: [string, EnvCheck][] }) {
  const styles = useStyles();
  return (
    // role="list", as ListPanel's: a list drawn without bullets loses its role in Safari.
    <ul role="list" id={CHECKS_LIST_ID} className={styles.checks} data-env-checks>
      {rows.map(([key, c]) => (
        <li key={key} className={styles.check} data-check={key} data-ok={String(c.ok)}>
          <Caption1>
            <span aria-hidden="true">{c.ok ? "✓" : "!"}</span>
            <span className={styles.hidden}>{c.ok ? "passes" : "fails"}</span>
          </Caption1>
          <Caption1 className={styles.checkLabel}>{checkLabel(key, env.tracker)}</Caption1>
          <Caption1 className={styles.checkDetail}>{shownDetail(key, c)}</Caption1>
        </li>
      ))}
    </ul>
  );
}

/**
 * The one link a refused sign-in offers. The shared resolver decides where it
 * goes; an outside link is drawn as Fluent draws a link (the Home foot's "What is
 * ToolKit?"), so it wears the theme's link colours and Fluent's focus -- DocLink
 * draws a bare anchor for its callers to style. Any other kind stays DocLink's.
 */
function SignInHelpLink() {
  const help = signInHelp();
  const r = resolveLink(help.href, help.base);
  if (r.kind !== "out") {
    return (
      <DocLink href={help.href} base={help.base}>
        {SIGN_IN_HELP_LABEL}
      </DocLink>
    );
  }
  return (
    <TextLink href={r.href} target="_blank" rel="noopener noreferrer" title={help.title}>
      {SIGN_IN_HELP_LABEL}
    </TextLink>
  );
}

/** One setting card: its title, its line, the setting its `›` opens. */
interface CardFace {
  title: string;
  line: string;
  full?: string;
  setting?: string;
}

function settingCard(id: EnvCardId, env: EnvStatus, activeSpace: string): CardFace {
  switch (id) {
    case "hubFolder":
      return {
        title: "Hub folder",
        line: hubFolderLine(env.checks),
        full: env.checks.promptsVolume
          ? shownDetail("promptsVolume", env.checks.promptsVolume)
          : undefined,
        setting: "promptsRoot",
      };
    case "tracker":
      return {
        title: checkLabel("adoReachable", env.tracker),
        line: trackerLine(env.checks.adoReachable),
        setting: settingForCheck("adoReachable", activeSpace),
      };
    case "identity":
      return { title: "Identity", line: identityLine(env), setting: "email" };
    case "bridgeHost": {
      const { line, full } = bridgeHostLine(env);
      return { title: "Bridge host", line, full, setting: BRIDGE_HOST_OPENS };
    }
  }
}

/** A promoted card's face: the owning setting card's, or the check's own, with the failure as its line. */
function promotedFace(card: PromotedCard, env: EnvStatus, activeSpace: string): CardFace {
  const owned = (SETTING_CARDS as string[]).includes(card.id);
  if (owned) {
    const face = settingCard(card.id as EnvCardId, env, activeSpace);
    // The Hub folder card's own line already says read-only or not found.
    if (card.id === "hubFolder") return face;
    const reason = card.keys
      .map((k) => (env.checks[k] ? shownDetail(k, env.checks[k]) : ""))
      .join("; ");
    // Each card's › leads to the fix: a failing Bridge host has none, its line is the fix.
    return {
      ...face,
      line: lineWords(reason),
      full: reason,
      setting: settingForCheck(card.keys[0], activeSpace),
    };
  }
  const key = card.keys[0];
  const check = env.checks[key];
  return {
    title: checkLabel(key, env.tracker),
    line: check ? lineWords(check.detail) : "",
    full: check ? shownDetail(key, check) : undefined,
    setting: settingForCheck(key, activeSpace),
  };
}

export function EnvCard({ className }: { className?: string }) {
  const styles = useStyles();
  const { data: env, isLoading: loading, isError: error, isFetching } = useGetEnvQuery();
  // Not refetch(): the agent holds the ADO reachability answer for 45s, and the
  // point of this button is to ask again rather than to re-read the same reply.
  const [refreshEnv, { isLoading: isRefreshing }] = useRefreshEnvMutation();
  const openSettings = useOpenSettings();
  const communication = (env as EnvWithCommunication | undefined)?.communication;
  // A status panel: it wears that kind's minimum height so it lines up beside
  // the Log. Opening the checks never changes it.
  const minHeight = usePanelMinHeightClass("status");
  // The checks, open in place, and the body's height pinned while they are.
  const [open, setOpen] = useState(false);
  const [pinnedPx, setPinnedPx] = useState<number | null>(null);
  const bodyRef = useRef<HTMLDivElement>(null);
  // No Space switcher here: the avatar menu is the one place a
  // Space is switched, and the tip at the foot of Home says so.

  const toggleChecks = () => {
    if (open) {
      setOpen(false);
      setPinnedPx(null);
      return;
    }
    setPinnedPx(bodyRef.current?.getBoundingClientRect().height ?? null);
    setOpen(true);
  };

  let content: ReactNode = null;
  if (error) {
    content = (
      <EmptyState
        icon={<PlugDisconnectedRegular />}
        tone="error"
        title="Could not read this machine's environment"
        detail="The agent did not answer. Nothing was read."
      />
    );
  } else if (env) {
    const activeSpace = env.config?.activeSpace ?? "";
    const health = envHealth(env);
    const promoted = health.promoted;
    const promotedIds = new Set(promoted.map((p) => p.id));
    const info = spaceInfoLine(env);
    const failing = health.failing;
    // The grouped row holds Store sync (absent from an older agent, and at the
    // top while its read failed) and Teams messages (with its module on and a
    // recipient to show). It is drawn only when it holds one of them.
    const syncInGroup = env.hubSync != null && !promotedIds.has(STORE_SYNC_CHECK);
    const teams =
      env.features?.communication === true && communication && communication.recipients.length > 0
        ? communication
        : null;
    const pinned: CSSProperties | undefined =
      pinnedPx === null ? undefined : { height: pinnedPx, maxHeight: pinnedPx, overflowY: "auto" };
    content = (
      <div ref={bodyRef} className={styles.body} style={pinned} data-env-body>
        <Tile
          id="env-summary"
          title={health.title}
          subtitle={health.subtitle}
          // Named by its title, what it shows, with what it does said after it.
          // The count is in the title or in the subtitle, which describes the
          // button already: it is not said twice.
          nameAfter={`. ${open ? "Hide" : "Show"} the checks`}
          marker={
            <span
              className={mergeClasses(
                styles.mark,
                health.tone === "pass" && styles.markPass,
                health.tone === "warning" && styles.markWarning,
                health.tone === "danger" && styles.markFail,
              )}
              data-tone={health.tone}
            >
              {failing ? "!" : <CheckmarkRegular />}
            </span>
          }
          expanded={open}
          controls={open ? CHECKS_LIST_ID : undefined}
          onOpen={toggleChecks}
          data={{
            "data-env-card": "summary",
            "data-health": failing ? "failing" : "pass",
            "data-tone": health.tone,
          }}
        >
          {open ? <CheckList env={env} rows={health.rows} /> : null}
        </Tile>
        {info ? (
          <Caption1 className={styles.info} data-env-info>
            {info}
          </Caption1>
        ) : null}
        {promoted.length > 0 ? (
          <div className={styles.promoted} data-env-promoted>
            {promoted.map((card) => {
              if (card.id === STORE_SYNC_CHECK && env.hubSync) {
                return (
                  <HubSyncRow
                    key={card.id}
                    sync={env.hubSync}
                    failMarker={<span className={styles.dot} />}
                  />
                );
              }
              const face = promotedFace(card, env, activeSpace);
              // A failing Bridge host has nowhere to go: its line is the fix.
              const goes = card.id !== "bridgeHost";
              // A refused sign-in: one link under the tracker's card, in the
              // tile's own slot under its body -- a sibling of the button, never
              // inside it, at the tile's text inset -- to the section on signing in.
              const help = card.id === "tracker" && !!env.checks.adoReachable?.refusal;
              // A warning's line is drawn plainly; only a danger card's is coloured.
              const tone = cardTone(card);
              return (
                <Tile
                  key={card.id}
                  id={`env-failing-${card.id}`}
                  title={face.title}
                  subtitle={face.line}
                  described={face.full}
                  nameBefore="Fix "
                  nameAfter=" in Settings"
                  tone={tone === "danger" ? "danger" : "default"}
                  marker={
                    <span
                      className={mergeClasses(styles.dot, tone === "warning" && styles.dotWarning)}
                      data-tone={tone}
                    />
                  }
                  onOpen={goes ? () => openSettings(face.setting) : undefined}
                  data={{ "data-env-card": card.id, "data-failing": "true", "data-tone": tone }}
                >
                  {help ? (
                    <Caption1 data-env-sign-in-help>
                      <SignInHelpLink />
                    </Caption1>
                  ) : null}
                </Tile>
              );
            })}
          </div>
        ) : null}
        <TileGrid label="Settings">
          {SETTING_CARDS.filter((id) => !promotedIds.has(id)).map((id) => {
            const face = settingCard(id, env, activeSpace);
            return (
              <Tile
                key={id}
                id={`env-${id}`}
                title={face.title}
                subtitle={face.line}
                described={face.full}
                nameBefore="Open "
                nameAfter=" settings"
                onOpen={() => openSettings(face.setting)}
                data={{ "data-env-card": id }}
              />
            );
          })}
        </TileGrid>
        {/* The grouped row. Alone, either card takes the width. */}
        {syncInGroup || teams ? (
          <TileGrid label="Sync and messages">
            {syncInGroup && env.hubSync ? <HubSyncRow sync={env.hubSync} /> : null}
            {teams ? <EnvRecipients communication={teams} /> : null}
          </TileGrid>
        ) : null}
      </div>
    );
  }

  const pill = env ? envPill(env) : null;
  return (
    <PanelFrame
      className={mergeClasses(className, minHeight)}
      loading={loading}
      loadingLabel="Checking environment..."
      headerLeft={
        <Subtitle2 as="h2" style={{ margin: 0 }}>
          Environment
        </Subtitle2>
      }
      headerRight={
        env && pill ? (
          <>
            <RefreshButton
              onClick={() => void refreshEnv()}
              isFetching={isFetching || isRefreshing}
            />
            {/* The tier in one word, never the error colour: a failure's colour
                is its own card's. */}
            <Tooltip content={pill.tooltip} relationship="description">
              <Badge color={pill.color} appearance="filled" size="large">
                {pill.label}
              </Badge>
            </Tooltip>
          </>
        ) : undefined
      }
      footerLeft={
        env ? (
          <div className={styles.foot} data-env-foot>
            {/* Which build this is: consts.json's version, as the agent serves it. */}
            {env.version && <Caption1>Version {env.version}</Caption1>}
            <Caption1>{env.os}</Caption1>
            {env.pythonVersion && <Caption1>Python {env.pythonVersion}</Caption1>}
            {env.nodeVersion && <Caption1>Node {env.nodeVersion}</Caption1>}
            {env.container && <Caption1>Docker</Caption1>}
            <Caption1>up {uptimeWords(env.uptime)}</Caption1>
          </div>
        ) : undefined
      }
      body={
        <>
          {content}
          {/* The hairline over the foot: the runtime line is the panel's last word. */}
          {env && !error ? <HairlineDivider /> : null}
        </>
      }
    />
  );
}
