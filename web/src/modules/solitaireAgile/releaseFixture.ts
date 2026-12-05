import fs from "node:fs";
import path from "node:path";
import type { ReleasesResponse } from "./api.solitaireAgile";
import type { ReleaseMilestone } from "./releases";

// The Releases tab's tests read the SHARED table (Tests/fixtures/rituals/releases.json),
// the reads Tests/test_ritual_releases.py holds the route to serve unchanged, and the
// GitHub milestone rows a release's frame draws -- which nothing in the app feeds until
// GitHub milestones are mapped to releases, so ReleaseFieldset.test.tsx is where they
// render. Test-only: nothing in the app imports this file.

const FIXTURE = path.resolve(__dirname, "../../../../Tests/fixtures/rituals/releases.json");

const table = JSON.parse(fs.readFileSync(FIXTURE, "utf8")) as {
  reads: Record<
    "shipped" | "planned" | "nothingWaiting" | "noTags" | "noBranch" | "behind" | "noClone",
    ReleasesResponse
  >;
  milestones: ReleaseMilestone[];
};

export const RELEASE_READS = table.reads;
export const RELEASE_MILESTONES = table.milestones;
