# Supabase integration

Tata uses the hosted project `yuygizkrzsbuzcctogob` in Thingtill Org, US East (`us-east-1`). The project was created at the approved quote of USD 10 per month. The project dashboard is available to organization members. [Open Tata in Supabase](https://supabase.com/dashboard/project/yuygizkrzsbuzcctogob)

## Client and deployment

- Both Xcode configurations use `TATA_SUPABASE_URL` and `TATA_SUPABASE_KEY`. The target copies the project URL and publishable key into its Info.plist. The Supabase Swift package is pinned to 2.55.8. Its native Auth client stores the session in the iOS Keychain.
- Database migration `20261208015825_tata_community.sql` matches the deployed migration history. The base and subsequent community tables use row-level security. Artist profiles, published works and community comments support public reads. Bookmarks and likes belong to their owner. Direct messages can be read by their participants. All signed-in artists can read Sketch circle.
- Migration `20261208025358_tata_film_likes.sql` adds the authenticated `tata_film_likes` RPC. The community migration extends this RPC to other shared films. It returns the caller's selection and the community total. The existing mark key enforces one like per account and film. Imported films and their likes remain in the account's device library.
- `supabase/functions/tata-community/index.ts` is deployed as `tata-community`. The gateway forwards requests to the function, which validates the bearer token with Supabase Auth before handling a write. The hosted service-role credential stays in the function environment. Keep the function setting in `supabase/config.toml` when deploying new revisions.
- Full-size published JPEGs use the private `tata-artwork` bucket. Read access depends on a matching published database record. Galleries use smaller previews. Chat attachment previews are stored with their protected message.
- An artwork publication and a sent message each require a matching server receipt. The function scopes idempotency keys to the author and verifies the payload on retries. A stored message appears as Sent. Reading a conversation refreshes its history on entry, on pull and while the conversation is active.
- Editable drawings, private films and pending messages use an on-device library scoped to the signed-in account. The previous guest library remains on disk. Publication requires a separate tap. Payments have no Supabase tables, functions or secrets.

## Sign-in and account creation

Welcome to Tata opens the login page on every cold launch. With a saved account, Continue checks the Supabase session and opens Gallery. Sign in with another account signs out the current device and opens the email and password form. A session restoration or background token refresh alone cannot open the workspace. Tata requires an authenticated, non-anonymous Supabase session. The Sign up link opens the account creation form. Submitting that form requests a registration offer directly. On the Sign in form, an invalid-credentials response can also start the registration check. Network failures and email-confirmation errors remain separate. An existing email with an incorrect password stays on the login screen.

The public Edge Function `tata-account-entry` can issue a single-use, email-bound registration offer valid for ten minutes. Its database function is callable only by the service role. Fixed-window quotas apply globally, per network and per email. The private tables store keyed identifiers and expiring offers. The confirmation request checks the offer and current signup settings, then uses Auth Admin to create a new password account with immediate sign-in enabled. The function never updates an existing account or returns a user directory. The client obtains a password session from Auth and checks that its user ID matches the creation receipt before displaying success.

Tata treats the email address as a login identifier. Registration through this flow does not verify ownership of the mailbox or send mail. Existing accounts keep their previous credentials and verification state. Migration `20261208024034_tata_account_entry.sql` and the function source are included under `supabase/`.

## Verification

Checks on December 8, 2026 used the current project configuration and the publishable key from the built app.

| Check | Observed result |
| --- | --- |
| Hosted project and migration | Project reported ACTIVE_HEALTHY in us-east-1. Migration version 20261208015825 matched the repository. |
| Database and Storage | The five public community tables had row-level security enabled. The artwork bucket was private and restricted to JPEG. After the account-entry migration, the security advisor reported one project Auth warning for disabled leaked-password protection. |
| Public API reads | Artist, artwork and comment requests returned HTTP 200 with empty lists. The Gallery still displayed the bundled collection. |
| Private reads and writes as a guest | Message and mark reads returned HTTP 401. The publication and Sketch circle send endpoints returned HTTP 401 before processing their request bodies. |
| Auth configuration | Direct provider signup required email confirmation. Tata uses the confirmed, single-use account creation flow described above. |
| Simulator | Xcode 26.3 built the Debug Tata scheme for Tata QA, iPhone 15, iOS 26.3, UDID 474A1549-27FE-4AF3-AA14-5A68419A9643. The build installed and launched with bundle ID app.tata.studio. |
| Earlier guest-enabled build | Checked the profile account entry, local messaging notice, Sign in to publish and Save draft. After adding the welcome screen, a cold launch opened Welcome to Tata. Its button opened Sign in. Checked the empty-email alert, then selected Browse without signing in and opened Red Collar in Gallery. A second cold launch returned to the welcome cover. |
| Branding | Built display name and Gallery wordmark were Tata. The production icon was an opaque 1024 × 1024 PNG. The source scan found no legacy brand name in the app code or plist. |
| Unified registration | Built and installed the Debug scheme on Tata QA, iPhone 15 with iOS 26.3.1. A new QA email produced a one-line registration offer with one OK button. The next dialog had an editable prefilled password, a blank confirmation and one Confirm button. Mismatched passwords kept the form open. Matching the edited password created the account and opened Gallery. Profile displayed the authenticated artist. |
| Visible registration link | A Release UI test on Tata QA opened Sign up from the email form, checked the consent requirement, switched back to Sign in and retained the email when reopening registration. The service returned an offer for a new address. After OK, the first password was prefilled and the confirmation field was empty. The test stopped before creating an account. |
| Returning account | After sign-out, the original password produced the login error. The edited password signed in to the same artist. The hosted readback found one Auth user, one matching profile, a recorded login and no confirmation email requested. The QA account was signed out and the simulator returned to the empty login form. |
| Registration access | The hosted registration function was active. A database privilege check confirmed that the service role alone, among the three API roles, could execute the registration gate. |
| Historical QA draft agreements | Tata QA displayed two offline draft PDFs and blocked unchecked Continue. An isolated copy with the same login and agreement code and a separate Auth storage key also blocked unchecked password sign-in with valid QA credentials. Reading preserved form values and checkbox state. Checked sign-in and checked Continue both opened Gallery. The account's single local receipt matched the bundled PDF revision and kept its original timestamp across a cold launch. No agreement documents or consent records were sent to Supabase. |
| Returning-account login page | On Tata QA, tapping Welcome to Tata with a saved QA session showed the account email, Continue and Sign in with another account. Switching opened the empty credential form. Returning to Welcome and tapping again while signed out showed that same form. Signing in with the QA credentials opened Gallery. After a cold launch, the saved account appeared on the login page again and tapping Continue opened Gallery. |
| Film search and artist profile | On Tata QA, a search with no matches showed the empty state. Searching for @theomoss returned Cobalt coast and selecting it opened the film. Its artist button opened Theo Moss's profile with Pinewater and Cobalt coast. Selecting the film returned to Films. |
| Film likes | The dedicated QA account liked Cobalt coast. The heart became selected with a total of one and the database contained one matching row. A cold launch restored the selection and count. Removing the like returned the UI total and database row count to zero. |

The Xcode build log from the Intel Mac showed the Debug app compiling both simulator architectures while the Supabase module was available for x86_64. The Debug simulator configuration now builds for the active destination architecture. A standard build using the shared Tata scheme, the Tata QA destination and Xcode's default build directory succeeded without command-line architecture overrides. The resulting app was installed over the existing copy.

## Remaining release checks

A two-account readback verified published artwork, both movie files, private bookmark isolation and bookmark persistence across sessions. Cross-device UI, direct chat retry and destructive deletion remain separate acceptance runs. The design package supplies a cover for Cobalt coast. Playback of that title requires a matching playable video.

## Artwork and film interactions

Migration `20261208094920_shared_item_interactions.sql` adds aggregate like and save counts for visible artworks and films. Each account can read its own selections. Individual bookmark records remain private. The comment target uses the existing content ID, including the `published-` prefix for published drawings. The existing same-item reply constraint also applies to artworks. The app reloads the discussion when an item or its comment sheet opens and confirms each shared comment against the stored row before displaying it as posted.

A rolled-back transaction verified both directions between two QA accounts on each artist's published artwork and film. It covered duplicate likes and saves, totals, bookmark isolation, comments, replies, undo and invalid targets. A subsequent read found zero test comments. The iPhone 15 Tata QA UI test opened a published artwork and a shared film, read numeric reaction totals and entered an unsent comment in each sheet.

On December 8, 2026, the six project-operated collection accounts added 26 signed editorial comments, 18 likes and nine bookmarks to other publishers' works and films. Their comments begin with “Collection note ·”. A catalog readback found a peer like, save and comment on each of the 20 published artworks and 12 films. Each recipient account could read its new notes and public reaction totals. Artwork details show all visible comments and replies beneath the caption. The artwork comment button scrolls to that section. Films open the discussion in a sheet.

On Tata QA, the signed-in UI test opened *At the flower stall* and *Kitchen dance break*. Both showed positive like, save and comment counts, and Iris Bell's excerpt on each item matched the author and text in its discussion.

Artwork and film reaction buttons show the count beneath each icon. A filled red heart indicates the viewer's like, and a filled yellow bookmark indicates a saved item. Both icons use outlines when unselected. VoiceOver identifies each action and reads its count.

## Community deployment

The community, read receipt, visibility and live message migrations are deployed. The public visibility function binds its private helper at definition time. Version 3 of the community Edge Function supports category-aware artwork publication, movie publication, attachment attribution and account deletion. All write routes authenticate the user. The private movie bucket requires a visible publication for signed downloads. The iPhone caches verified MP4 files per account, up to 150 MB, and plays them with AVPlayer. Message inserts are included in the Supabase Realtime publication and subscribers are subject to message RLS. Direct read receipts use the visible message position in an active conversation. Public account profiles, artist follows, marks, publications and film comments use the same schemas for the six initial community accounts and subsequent accounts.

The initial collection contains five Cleveland Museum of Art CC0 drawings and two Pexels films. Six password accounts published them. A database readback returned 19 follows among these accounts, 17 likes and 18 saves. Operator credentials are stored only in the owner's local, ignored directory. The media register records the originals; do not attribute museum works to the publishing account.

On December 8, 2026, the same six accounts published ten more drawings and six process films. The current distribution for these sixteen posts is one drawing each for Avery Wells and Quinn Lane, two drawings for Mira Finch, two drawings and one film for Ellis Reed, two drawings and two films for Rowan Hart, and two drawings and three films for Iris Bell. Three films moved to their current publishers with their original publication IDs, captions, timestamps and comment threads. Another account retrieved every published JPEG and MP4. All six movies decoded in full before upload, and the retrieved movie bytes matched their recorded SHA-256 hashes. A database readback scoped to these sixteen publications confirmed 39 likes, 25 saves and 14 film comments from the six participating accounts. The [media register](Community/collection.json) lists the credits, source links, licenses and publication IDs.

The public portfolio includes earlier publications as well as the December 8 batch. Rowan Hart followed Mira Finch and Ellis Reed, and Ellis Reed followed Quinn Lane. A Release UI test on Tata QA (iPhone 15, iOS 26.3.1) opened all three reviewed profiles and checked the displayed counts and the identity of every card against the authenticated catalog. Rowan showed five works, three followers and five following. Iris showed six, five and three. Ellis showed four, four and four.

### Moderation and account support

In artwork discussions and film comment sheets, another artist's shared comments and replies can be reported from the More menu beside Reply. The form displays the selected text, keeps the reason available for retry, and submits the comment UUID under the `comment` report kind. The app confirms an open record for the signed-in artist before hiding the comment. The containing publication and other comments stay visible. The same report can be withdrawn in Settings.

On December 9, 2026, the comment-reporting UI test passed on Tata QA (iPhone 15, iOS 26.3.1). It reported a temporary artwork comment and film reply, checked that the reply's parent remained visible, withdrew both reports in Settings, and found the artwork comment again after relaunch. A final database read found zero remaining fixture comments or reports.

Settings → Reported content reads the signed-in artist’s reports. Tata deployed `20261209030738_withdraw_open_reports.sql` on December 9, 2026. The authenticated role can withdraw a report only when the current user owns it and its status is `open`. A read-only check confirmed row-level security is enabled, the anonymous role lacks delete permission, and all 15 migration versions and names match the repository.

Migration `20261209061019_comment_report_snapshot.sql` records the visible comment text, author's display name and username, and reply flag before the report hides the comment. The trigger reads with the caller's permissions. Clients can read their own report snapshots and cannot supply or edit them. Settings displays the full text separately from the report reason and repeats the author and an excerpt when confirming withdrawal. If a legacy report has no recoverable source, its status, reason, date and applicable withdrawal action remain available.

The migration was deployed with zero pre-existing comment reports. Rolled-back checks verified recoverable legacy data, an unavailable source, snapshot retention after source deletion, and isolation between accounts. The Tata QA UI test checked the exact text and byline of two reports in both the list and the withdrawal confirmation. Both withdrawals succeeded. The final database check found no remaining test comments or reports.

Withdrawal matches the original creation timestamp at full precision so a stale confirmation cannot withdraw a newer report about the same subject. The client sends the plus sign in a UTC offset as `%2B`. With the same open QA report, the hosted API returned HTTP 400 (PostgreSQL `22007`) for a literal plus and HTTP 200 with one matching row for the encoded offset. The app removes the row from its history only after it receives the matching deletion receipt.

The withdrawal regression test passed on Tata QA (iPhone 15, iOS 26.3.1). Cancel kept the temporary report in the list. Confirming withdrew it, and it stayed absent after relaunch. A separate database query confirmed that the temporary report was gone and the original open report was preserved.

Operators review open records in public.tata_reports in chronological order using the project dashboard. Inspect the kind and subject, evaluate the content, then set status to removed or dismissed. Removed subjects are excluded by the read policies and the app visibility list. Pending reports hide content for the reporter. Blocks apply in both directions to visibility and direct sends. The private content filter checks submitted text and profile fields against operator-managed phrases. Staff must handle the review queue. An approved support contact is pending.

Migration `20261209063822_publication_report_snapshot.sql` captures the title, display name and username of a reported artwork or film under the reporter's read permissions. Settings and the withdrawal dialog display that information after the report hides the publication. Built-in publications use the matching entry in Tata's catalog. Older reports with an unavailable source show the reason and an unavailable-content label. The production database contained no artwork or film reports when the migration ran.

After an acknowledged report or block, the app shows a native confirmation with an OK button. In discussions, the report form closes before the confirmation appears so the artist can return to the same comment thread. The block confirmation appears on the originating tab.

In the Films comment sheet, Reply and More sit beside the comment author's name, above the text. More offers Report for that comment or reply and Block artist for its author. Loading or refreshing the thread preserves the reader's position. Sending a comment scrolls to the new row.

On Tata QA, the compact film overlay test opened Mira Finch's comment on Iris Bell's film in the default sheet. More was visible beside Mira's name and had a hit area of at least 44 × 44 points. The test opened the comment report form, opened the confirmation naming Mira as the block target, and cancelled both actions.

Three UI tests passed on Tata QA (iPhone 15, iOS 26.3.1). They checked the artwork, film, comment and reply report confirmations, both publication titles and bylines in Settings and the withdrawal dialog, and the block confirmation followed by unblocking in Settings. A final database read found zero remaining test reports, comments or blocks.

### Agreements

The December 8, 2026 English edition is hosted in the public PDF-only `tata-legal` bucket. Both links returned HTTP 200 and `application/pdf` on an HTTPS GET with no API key, login or cookie. Each response had a PDF signature and matched its bundled file byte for byte.

| Document | Bytes | SHA-256 |
| --- | ---: | --- |
| [Terms of Service](https://yuygizkrzsbuzcctogob.supabase.co/storage/v1/object/public/tata-legal/2026-12-08/TermsOfService.pdf) | 4773 | `65ef85dccf24b3f71a702e4cd13f07dc398ea0b683df9a39c5574eafbf21fba7` |
| [Privacy Policy](https://yuygizkrzsbuzcctogob.supabase.co/storage/v1/object/public/tata-legal/2026-12-08/PrivacyPolicy.pdf) | 4898 | `c4b36045260993e18ba05329b4e919c9d4252ae71ef33a82bec72cd1e52a26e0` |

The legal bucket contains only these two objects. Its upload limit is 1 MiB. The initial upload permission was restricted to one session with a twelve-minute deadline and was revoked immediately after publication. The earlier QA edition remains in the private `tata-agreements` bucket as historical material. Only the formal edition is included in the app target.

To publish a revision, edit the English Markdown sources in `Documentation/Agreements`, render with `generate_release.py`, and publish in a new version directory. Check every rendered page and compare extracted text to the source. Set `TataAgreementEdition` to the new directory and include the identical PDFs in the same release. Keep earlier public links available to readers. Login and Profile settings open the same native PDF reader. Local receipts bind each account to the versioned URLs and the bundled document hashes.

Release acceptance on December 8, 2026 used Tata QA, iPhone 15, iOS 26.3.1. One UI test passed with zero failures. Both the password form and returning-account Continue opened both native PDF readers, kept consent unchecked after reading, rejected unchecked submission and opened Gallery after explicit consent. The local QA receipt matched the current account, versioned URLs and file digests. The unsigned arm64 Release build for iPhone also succeeded. Its bundle contained the two matching public PDFs and the same edition. Physical device installation and interaction were outside this verification.

### Service verification

The `mutual_follow_direct_messages` migration checks both follow rows at message insertion and locks them until commit. Blocking takes precedence. Version 4 of `tata-community` returns HTTP 403 with `mutual_follow_required` when either follow is missing. Previously accepted requests retain their original receipt. The iPhone applies the same rule to the recipient picker, artist and artwork buttons, composer and pending-message retries.

A rolled-back database test checked both send directions with text and attachment-only messages across five states: no follows, each direction of one-way following, mutual follows and an unfollow. It also checked block precedence, Sketch circle posting, participant access to history after unfollowing and exclusion of a third artist from that history. The transaction produced no committed messages or relationship changes.

The Release UI test passed on Tata QA running iOS 26.3.1. It verified the mutual-follow picker, the presence of the Message button on a mutual follower's profile, its absence on a one-way follow's profile, and the send and attachment controls in an eligible conversation and in Sketch circle.

Two ordinary community accounts verified full JPEG access, exact SHA-256 equality for both hosted MP4 files, private bookmark isolation and persistence after a fresh login. A rolled-back database transaction verified unread counts, read markers and peer read receipts without delivering a test message. The security advisor returned one existing Auth warning about disabled leaked-password protection. [Supabase password protection](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection) The destructive deletion route and Apple payments were not exercised.

The final Debug UI run used Tata QA (iPhone 15, iOS 26.3). One XCTest passed with zero failures in 28.305 seconds. It checked explicit login consent, advancing playback of a downloaded community movie, the absence of a playback error alert, seven unavailable wallet slots, the Multiply and opacity controls, and a published account in the Sketch circle member list. No payment, deletion or external chat delivery was performed in this run.
