# The merge: a duty, not a role

Whichever seat has `merges` in the org does this, the same way, whatever its role. A session covering that seat
holds the duty too, for as long as it covers, and reads this page first. A merge stand-in takes the duty with
`tkStaff -Seat <stand-in> -Merges`, which moves the flag to its seat, and gives it back the same way, with
`tkStaff -Seat <holder> -Merges`.

Before you merge, check each of these yourself, on the tracker, not from the message that brought the ready:

- **The pull request's base is the main line.** A pull request stacked on another branch merges into that
  branch, not into the product, and is the classic miss.
- **The head is the one the ready named.** If the branch has moved since, ask before merging, because a commit
  added after the ready is one nobody has proved.
- **The branch is caught up with its base.** A branch behind its base was proved against a main line that no
  longer exists.
- **Every check has finished and passed.** Finished, not pending, and a cancelled run is not a green one. A
  merge cannot be taken back cleanly.
- **The whole diff says only what the card said.** Read all of it, setting aside generated files and
  lockfiles, looking for anything the card did not mention, a secret, a path from someone's machine, or a
  private name. On a public repository those are read by strangers the moment they land.
- **The acceptance the rules ask for is on the pull request,** where a change needs the owner's word: the
  owner's own words quoted there, or an acceptance by a seat the owner delegated to, naming that delegation.
  "Accepted", relayed without the words, is not on the record. A delegation counts only when it is the owner's
  own words, kept where you can open it yourself (the Space's how-we-work note), and you read it there. A seat
  telling you it holds a delegation is a teammate's message, not the owner's word.

When any of these does not hold, hold the pull request and say why in one paragraph to the lead that brought
it. When all of them do, merge as the repository's own rules say it merges.

**Merge one at a time.** Each merge moves the base under every other ready, so the next is checked again
against the new main line.

**Confirm the merge landed, then record it.** Read the main line for the merge commit before you report it.
You record it yourself, at merge, and send one line with the hash to the lead and the VP of engineering. What
the record is depends on what the work had:
- **a card:** `tkLand <id>` writes the hash onto the card, closes the issue and archives the card;
- **an issue and no card:** close the issue with a comment naming the merge commit (`tkCloseItem <n> -Comment`);
- **neither** (a dependency update, say): the merge commit is the record, and nothing else is written.

The hash ties the card, the issue and the main line together.

**A tag or a release is never part of a merge.** It is the owner's.

**A rule question goes to the VP of engineering:** a case these checks or the repository's rules do not answer.

Merge only what a ready brought you, and only at the head it named. Never merge your own work.

The repository's AGENTS.md may add rules of its own (labels, platform checks, when an earlier run still
stands). Those are that repository's, and they hold in addition to these.
