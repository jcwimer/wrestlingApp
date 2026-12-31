# Protect tournament matches from deletion

## 1. Contract

Protection begins when the first match row exists. It does not depend on the tournament date, a result, mat assignment, or a generation flag. Unfinished matches, future rounds, placeholders, forfeits, BYEs and finalized results all count. Protection ends when no matches remain and resumes as soon as matches exist again.

Only three workflows may remove persisted matches, always for **one entire tournament**:

1. The current owner explicitly confirms **DELETE ALL MATCHES**.
2. The current owner restores a saved backup or imports manual JSON. Clearing matches is the first destructive step of the replacement transaction.
3. Scheduled cleanup determines that the tournament qualifies for permanent deletion and explicitly clears matches first.

No single-match or single-weight deletion, implicit regeneration, parent cascade, delegate override, or general-purpose force parameter is permitted. The cleanup job has no user-facing bypass. These rules apply to application requests, callbacks, services, jobs and maintenance tasks. Database administration outside the application is outside scope.

## 2. Ordinary operations

Apply existing permissions first. Then determine whether the **specific records being removed** affect a match. An owner is subject to the same restrictions as everyone else. Never silently delete the parent, detach a participant, or remove a portion of the requested records to make an operation succeed.

| Operation | Required behavior |
| --- | --- |
| Delete wrestler | Reject if any match references the wrestler as `w1`, `w2` or `winner_id`. Otherwise allow under existing permissions, even if other wrestlers in that weight have matches. |
| Delete school | Reject if any wrestler being removed is referenced as above. Otherwise allow, including an empty school. |
| Delete weight | Reject if any match uses its `weight_id`, even with no assigned participants, or any wrestler being removed is referenced by a match. Otherwise allow. |
| Replace weight classes | Block all preset buttons and arbitrary `customValue` submissions while matches exist. These replace the whole weight list and roster. Check before any changes. |
| Delete tournament | Block while any matches exist. The owner must explicitly clear matches, then separately confirm tournament deletion. With no matches, preserve existing owner-only deletion. |
| Generate Brackets | Allow the existing authorized roles only when no matches exist. Never wipe as preparation. Reject repeat requests at submission and recheck in the worker before changing flags, scores, seeds, queues or brackets. |
| Delete mat | Allow under existing permissions. Nullify `mat_id` on affected matches, remove the mat and its assignment rules, preserve all matches and results, and refresh boards. Eligible unfinished bouts return to the unassigned list. |
| Reset Bout Board | Continue to clear assignments and queues without deleting matches, results or scores. |
| Other changes | Preserve current permissions and restrictions for creation, edits, bracket adjustments, scoring, forfeits, advancement and delegation. This feature does not freeze the lineup or protect results against authorized edits. Reject changes that would orphan matches or move referenced records across tournaments. |

Check actual references, including inconsistent cross-weight references. Fail safely on conflicting tournament associations. A school or weight containing both affected and unaffected wrestlers must remain entirely intact. For a permitted deletion, preserve existing cleanup of that record's own dependents, including adjustments. No unrelated bouts, mat queues or scores may be reset.

Hide or disable blocked actions with a reason wherever practical, including school-key views, weight pages, tournament lists and Director Links. Remove obsolete warnings that deleting a wrestler or generating brackets will erase matches. For an authorized but blocked request, explain the conflict, for example: “This wrestler appears in a match. Only the tournament owner can clear all matches from Director Links.” Direct requests and stale forms get the same protection. Never return a success notice on rejection.

## 3. Permissions

Ownership means a signed-in user whose ID matches the destination tournament's current, non-null `user_id`. Ownership takes precedence if the owner also has a delegate row. An ownerless tournament has no authorized owner. Public visibility grants no additional management rights.

| Action | Owner | Tournament delegate | Everyone else |
| --- | :---: | :---: | :---: |
| List, view and create backups | Yes | Yes | No |
| Delete a saved backup | Yes | No | No |
| Restore a saved backup | Yes | No | No |
| Import manual JSON | Yes | No | No |
| DELETE ALL MATCHES | Yes | No | No |

Use the same authorization rules in views and controllers. `:manage` currently includes delegates and cannot by itself protect an owner-only action. Scope saved backup lookups to the destination tournament. Reject foreign backup IDs even when the caller owns both tournaments. Authorize before disclosing backup contents, changing data or enqueueing work. Keep current environment restrictions on displaying the manual import form; enforce ownership on the endpoint in every environment.

For queued restore/import, pass the initiating user's server-derived identity and verify current ownership again immediately before destructive work. Reject revoked access, missing destinations and stale requests. Recheck backup creation rights in queued manual backup work. Preserve applicable automated backup behavior.

## 4. Owner workflow

1. Show **DELETE ALL MATCHES** under **Director Links → Tournament Actions** only to the owner when matches exist. Keep it visually distinct from Reset Bout Board and Generate Brackets.
2. Open a mobile-friendly confirmation screen showing the tournament name, match count, completed results at risk and a link to Manage Backups. Explain that all rounds, results, individual statistics and assignments will be erased, team scores reset, and manual adjustments retained. Recommend completing a backup first. No automatic backup is required.
3. Require typing `DELETE ALL MATCHES` exactly. Validate on the server. Cancel or missing/incorrect text leaves everything untouched. A GET may display confirmation but must never mutate data. Use a CSRF-protected Rails member action, proposed `DELETE /tournaments/:id/delete_all_matches`.
4. Bind confirmation to the destination and reviewed match state. Reject stale confirmations if matches were replaced, added, removed or scored since review, even if the count is unchanged. A repeated submission against an empty tournament reports that no matches remain and changes nothing.
5. After commit, return to Director Links with the number deleted and make Generate Brackets available. Do not regenerate automatically.

### Manual clear postconditions

- Delete all and only the destination's match rows, including their result, stat, winner, timing and bracket data. Clear `queue1` through `queue4` on every destination mat. Zero stored school scores. Retain manual school and wrestler point adjustments for subsequent normal score calculation.
- Keep the tournament, owner, settings, schools, wrestlers, weights, seeds, bracket lines, mats, assignment rules, delegates, posts, backups and unrelated job history. A clear does not reset registration or change permissions.
- Invalidate affected bracket, result, wrestler, team score, match list, print and board caches. Refresh live mat and bout boards after commit. Reloaded and connected views must not display deleted bouts. Stale scoring or advancement work must not repopulate cleared data.

## 5. Restore and backup format

### Restore sequence

1. Present a replacement warning for saved restores and manual imports, including the destination, loss of current matches, and access/adjustment policy. Confirm before submission. The typed phrase applies to standalone deletion. Restore does not require a separate manual clear.
2. Validate the source, format, ownership, target mappings and delegate choice before destructive work. Repeat relevant checks in the worker under the tournament lock. Read any destination data needed for preservation before clearing. Invalid, empty or corrupt input cannot be interpreted as an empty tournament. A valid snapshot with `matches: []` is allowed and must explicitly warn that no matches will remain.
3. In one transaction, use the shared clear operation **first**, then replace the remaining tournament data and reconstruct references, results, mat queues, assignment rules, adjustments and permissions. Preserve destination tournament ID, owner and saved backup records. Ignore incoming ownership and operational flags. Do not commit an empty intermediate state or publish intermediate board updates.
4. Restore snapshot scores consistently with the restored results and adjustments. If adjustments were preserved from the destination, recalculate affected totals using normal scoring rules. Do not double-apply adjustments or trigger advancement that changes restored brackets. Restore queues using the new match IDs. Validate every required write, including mat rules.
5. On failure, roll back the entire replacement, including the clear, and restore the prior busy state. Mark the job failed with an actionable reason. On success refresh affected views and report completion. Distinguish “submitted” from “completed.”

### New backups and compatibility

Version the backup JSON. Include tournament delegates, school delegates and manual point adjustments in addition to today's snapshot. Include only the account references needed to resolve existing users; never serialize user credentials. Store unambiguous snapshot references for schools and wrestlers. Each adjustment has exactly one school or wrestler target and retains its signed decimal points. Restore references through a source-to-destination mapping, never by assigning source database IDs directly to new rows.

| Source | Adjustments | Tournament and school delegates |
| --- | --- | --- |
| New saved backup belonging to destination | Replace with snapshot, including an explicitly empty list. | Default to retaining current access. Offer an unchecked **Restore saved delegates** option. When selected, replace both lists with the snapshot, including empty lists. Warn that this can revoke current access and re-grant previously removed access. |
| Older saved backup | Preserve current adjustments for missing data. | Preserve current access for missing lists. Disable opt-in when no lists exist. |
| Manual JSON, including JSON claiming the destination's ID | Restore valid supplied adjustments; preserve existing adjustments when omitted. | Always retain destination access. Ignore incoming role grants and owner IDs. No opt-in. |

- Only a trusted saved backup scoped to this tournament may restore delegate grants. Resolve users to existing accounts; stop if a requested delegate cannot be resolved. Never create accounts or change the owner. Do not silently drop a grant or adjustment.
- For retained school access and adjustments, map to the corresponding rebuilt records. Use trustworthy stable references where available; otherwise require a unique match, such as school name and wrestler name within school and weight. Never guess among duplicates or trust coincidental numeric ID matches from another tournament. Missing or ambiguous targets stop the restore with a specific conflict report. The owner can correct the input or resolve affected assignments and retry.
- Preserve destination school access keys for matched schools on manual import; generate fresh unique keys for new schools. Do not import foreign credentials. Keep existing legacy support for absent posts, older mat rules, medical-default terminology, missing school email and empty match slots. Reject malformed lists rather than treating them as omitted.
- Existing backups remain readable. Older backups cannot recover adjustments or grants that were already lost. A backup must represent one consistent state. A queued backup is not proof that a snapshot exists.

## 6. Scheduled cleanup

Retain the current schedule and eligibility: owned tournaments with `date < 1.week.ago.to_date`. Exclude today’s exact cutoff date, newer tournaments, missing dates and already archived tournaments.

For each eligible tournament, classify it using fresh committed data:

- Exclude BYEs from numerator and denominator, including automatic and double BYEs. Recognize `win_type == 'BYE'` and known unprocessed BYE slots using existing bracket semantics. An unfilled future-round slot alone is not a BYE.
- `total` = all remaining match rows, including unfinished future rounds. `complete` = those rows with `finished == 1`, including completed forfeits and defaults. A null or zero `finished` is incomplete.
- **Delete** if `total == 0` or `4 * complete < 3 * total`. Use integer comparison without rounding. Explicitly clear **all** matches, including excluded BYEs, before removing the tournament and dependents, including posts, adjustments, backups and job records. Perform both steps atomically.
- **Archive** otherwise. Preserve the tournament, matches, results, scores, adjustments and other tournament data. Remove school and tournament delegates and saved backups, and null the owner as today. Do not clear matches. No user can subsequently clear or restore an archived tournament through these endpoints.

| Completed / countable | Outcome |
| --- | --- |
| Empty or BYE-only | Delete |
| 0/10, 2/3, 74/100 | Delete |
| 3/4, 75/100, 100/100 | Archive |
| 2/3 plus 20 completed BYEs | Delete |

**Release risk:** the old job archives a tournament with even one completed non-BYE result. The new rule permanently deletes some partially played tournaments and their backups. Before enabling it, report existing eligible tournaments changing from archive to delete, with IDs, dates and completion counts, for operator review. Also note that manually clearing an old tournament makes it eligible for deletion at the next cleanup.

## 7. Enforcement and integration

- Centralize the destructive operation. Remove automatic wipes from `Wrestler`, `School`, `Weight`, `Tournament#create_pre_defined_weights`, `Tournament#destroy_with_dependents!` and `GenerateTournamentMatches#standard_starting_actions`. Replace destructive match associations with restrictive behavior. Retire the single-weight wipe path in `WipeTournamentMatches`. Keep any necessary generation initialization independent of deletion.
- Guard both normal destruction and optimized `destroy_with_dependents!`/bulk paths **before** deleting adjustments, wrestlers or other dependents. `delete_all` bypasses Rails callbacks; the schema does not enforce `w1`, `w2` or `winner_id` references. A `Match` callback alone cannot enforce the contract.
- Serialize conflicting work per tournament using standard Rails transactions and locking. Recheck persisted data under lock, including eligibility for cleanup. Coordinate generation, scoring, backup capture, restore, clear and parent deletion. Reject or safely defer conflicts; never allow a queued generation, stale restore retry or duplicate submission to overwrite newer matches. A failed generation must not leave partial brackets or a stuck busy flag.
- Publish cache changes, broadcasts and follow-up work only for the committed final state. On failure leave prior data intact. Log destructive outcomes with tournament ID, actor or cleanup job, operation and counts, without backup payloads or permission keys.
- Review `lib/tasks/finish_tournament_204.rake`, `lib/tasks/finish_seed_tournaments.rake`, seeds and `loadtests/src/test/java/com/wrestlingdev/TournamentLoadSimulation.java`. Use fresh disposable tournaments or the confirmed owner workflow; never rely on automatic regeneration or introduce a privileged shortcut.

## 8. Acceptance tests

Use generated brackets with multiple schools and weights, live queues, finished and unfinished results, BYEs, manual adjustments and a second tournament as a control. Exercise pool-to-bracket, regular double elimination and modified 16-man generation. Reload from the database and compare match IDs **and attributes**, parent records, queues, scores, grants and adjustments. A count alone misses deletion followed by regeneration.

### Authorization and UI

- Run the same direct-request matrix separately for clear, saved restore, manual import and backup deletion: owner, owner also listed as delegate, tournament delegate, school delegate, valid school-key holder with and without a login, unrelated user, owner of another tournament, anonymous user, and ownerless destination. Cover public and private visibility. Supply otherwise valid payloads and confirmations to isolate authorization.
- Verify backup list/view/create for both allowed roles and denial for everyone else. Test foreign backup IDs, tampered destination IDs, forged actor/ownership parameters, revoked ownership before job execution, and forged delegate opt-in on manual import. Denials must leave data unchanged and enqueue no destructive work.
- Check Director Links and backup controls for each role, including mobile layout, empty tournaments and stale forms. Test cancellation, wrong case, blank text, direct GET, stale match state, repeated submission and successful exact confirmation. Verify actual backup creation through the rendered route.

### Cascades and generation

- Exercise controller requests, model destruction and optimized helpers for each row of §2. Include wrestler references in either slot and winner-only references, a school with mixed wrestlers, a weight with participant-free future bouts, cross-weight references, the tournament itself, all four preset weight sets and custom values. Assert rejected operations leave even the first dependent untouched.
- Demonstrate allowed deletion of an unreferenced wrestler, an unrelated populated school and a match-free weight while matches exist elsewhere. Repeat applicable requests as authorized delegates and school-key users. Verify normal deletion and weight replacement with zero matches.
- Strengthen `test/integration/bout_board_test.rb` to cover queued, finished, unassigned and other-mat matches. Verify only the deleted mat's assignments are nullified, its rules disappear and no bouts or results are lost. Test board reset separately.
- Generate twice, submit concurrent requests, and execute a queued generation after matches appear. Reject destructive regeneration without changing scores or seeds. Then clear as owner and regenerate successfully. Adapt existing regeneration tests to preserve their seeding assertions through the explicit workflow.

### Clear, restore and failure recovery

- Verify every manual clear postcondition, including retention of both adjustment types, zero scores, all four queue positions, live boards and isolation of the control tournament. Inject a failure after deleting matches and verify rollback.
- Run queued backup and restore jobs to completion. Round-trip a mid-tournament snapshot with results, stats, assignments, posts, rules, signed adjustments and both delegate types. Verify default access preservation, explicit replacement, intentional empty lists, deleted users, legacy omissions, foreign JSON, duplicate names, key collisions, owner preservation and saved backup retention.
- Verify a valid empty snapshot, corrupt saved data, malformed JSON, missing or ambiguous targets, invalid rules, and failure after clearing but before reconstruction. Assert clear precedes other destructive writes, rollback restores the original IDs and state, and no transient empty board is published.
- Race clear against scoring and backup capture, restore against generation, and cleanup against changing completion status. Test stale retries and job failures without partial state, stuck flags or cross-tournament effects.

### Cleanup and release

- Cover all examples in §6, the exact date boundary, missing dates, ownerless tournaments, unprocessed BYEs, null results, forfeits, future rounds, posts and repeated runs. Verify explicit clear first for deletion, no clear for archive, rollback on dependent failure and isolation between tournaments in one job.
- Update conflicting expectations in existing cleanup, authorization, backup/import and regeneration tests while retaining their original coverage. Do not remove tests. Run targeted Rails tests, then the full Rails suite and RuboCop; run Vitest if JavaScript changes. Verify transaction and concurrency behavior on MariaDB as well as SQLite. Confirm the load-test setup no longer depends on implicit deletion.
