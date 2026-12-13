import { useNavigate } from "react-router";
import { Tab, TabList, makeStyles, mergeClasses, tokens } from "@fluentui/react-components";
import { StandupPage } from "./StandupPage";
import { TriagePage } from "./TriagePage";
import { MilestonesPage } from "./MilestonesPage";
import { ROUTES } from "./paths";
import { TabRows } from "../../shared/TabRows";
import { lazyPart } from "../../shell/lazy";

// The Team Agile tab's pages, Standup | Releases | Triage | Org: one nav entry,
// and under it a strip of in-page tabs, each an ADDRESS -- the shape Home's
// Focus | Board | Sprint | Actions strip has, so a tab can be linked and
// Back walks between them. The pages themselves know nothing about the strip:
// StandupPage is drawn exactly as it was, Play and the attend call with it.

export type Ceremony = "standup" | "triage" | "releases" | "org";

// The Org page and the faces it draws are a chunk of their own, fetched when
// the Org tab is first opened: the standup never pays for them.
const OrgPage = lazyPart(
  () => import("./OrgPage"),
  (m) => m.OrgPage,
);

const CEREMONIES: { id: Ceremony; label: string; to: string }[] = [
  { id: "standup", label: "Standup", to: ROUTES.home },
  { id: "releases", label: "Releases", to: ROUTES.releases },
  { id: "triage", label: "Triage", to: ROUTES.triage },
  { id: "org", label: "Org", to: ROUTES.org },
];

const useStyles = makeStyles({
  page: { display: "flex", flexDirection: "column", gap: tokens.spacingVerticalS, width: "100%" },
  // Triage's board puts 14px between the tabs and the panel.
  triage: { gap: "14px" },
});

export function RitualTabs({ current }: { current: Ceremony }) {
  const navigate = useNavigate();
  return (
    <TabRows>
      <TabList
        size="small"
        selectedValue={current}
        onTabSelect={(_e, d) => {
          const next = CEREMONIES.find((c) => c.id === d.value);
          if (next && next.id !== current) navigate(next.to);
        }}
        aria-label="Team Agile ceremonies"
      >
        {CEREMONIES.map((c) => (
          <Tab key={c.id} value={c.id}>
            {c.label}
          </Tab>
        ))}
      </TabList>
    </TabRows>
  );
}

export function RitualPage({ ceremony }: { ceremony: Ceremony }) {
  const styles = useStyles();
  return (
    <div className={mergeClasses(styles.page, ceremony === "triage" && styles.triage)}>
      <RitualTabs current={ceremony} />
      {ceremony === "triage" ? (
        <TriagePage />
      ) : ceremony === "releases" ? (
        <MilestonesPage />
      ) : ceremony === "org" ? (
        <OrgPage />
      ) : (
        <StandupPage />
      )}
    </div>
  );
}
