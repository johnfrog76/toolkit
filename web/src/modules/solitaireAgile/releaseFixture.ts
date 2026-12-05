import fs from "node:fs";
import path from "node:path";
import type { ReleasesResponse } from "./api.solitaireAgile";
import type { ReleaseMilestone } from "./releases";

// The Releases tab's tests read the SHARED table (Tests/fixtures/rituals/releases.json),
// the reads Tests/test_ritual_releases.py holds the route to serve unchanged -- `wrapped`
// a plan that wraps GitHub milestones, `wrappedUnread` the same with the tracker not
// read, `timeline` shipped releases with their cards, notes and checkpoints and the plans
// after the next -- and milestone rows on their own, which ReleaseFieldset.test.tsx draws one by
// one. Test-only: nothing in the app imports this file.

const FIXTURE = path.resolve(__dirname, "../../../../Tests/fixtures/rituals/releases.json");

const table = JSON.parse(fs.readFileSync(FIXTURE, "utf8")) as {
  reads: Record<
    | "shipped"
    | "planned"
    | "nothingWaiting"
    | "noTags"
    | "noBranch"
    | "behind"
    | "noClone"
    | "wrapped"
    | "wrappedUnread"
    | "timeline",
    ReleasesResponse
  >;
  milestones: ReleaseMilestone[];
};

export const RELEASE_READS = table.reads;
export const RELEASE_MILESTONES = table.milestones;
