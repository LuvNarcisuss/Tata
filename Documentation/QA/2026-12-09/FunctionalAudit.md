# Tata functional audit

December 9, 2026. The audit used the working copy of Tata, the shared Tata scheme, Xcode 26.3 (17C529), and the dedicated iPhone 15 simulator named Tata QA. Xcode reports iOS 26.3.1 (23D8133), a 393 × 852 pt viewport and UDID 474A1549-27FE-4AF3-AA14-5A68419A9643. The application source and project configuration were preserved. Supplemental XCTest code ran from a temporary copy of the test project referencing the same application sources.

## Scope

The 21 project artboards, welcome, authentication, agreements, account switching, Settings, moderation, private media and StoreKit were in scope. The owner limited actions in the hosted community to inspecting their entry points. Public posting, sending messages, filing reports and account deletion stopped before submission. Test runs created private drafts, imported media and a local film comment in QA app storage. The QA wallet test installations were kept separate from the normal application.

## Reproduced behavior

- **A local purchase was left without credit after interruption.** In the existing isolated bundle, the 400-Diamond pack returned the native success alert identifying Xcode as the environment. The balance behind the alert was still 112,700. The first test ended while that alert was up. After relaunch, Tata reported that it could not identify the wallet for a pending purchase and disabled Buy. A file read found seven earlier Xcode credits totaling 112,700, one pending intent for the 400-Diamond product and zero credits dated December 9 in that account. Tapping Retry wallet and waiting another 16 seconds left the balance at 112,700. The ledger stores no transaction ID or timestamp for a pending intent. See [the success and recovery screens](WalletInterruption.jpg). This observation concerns the interrupted Xcode run.

- **Selecting a film can leave its page blank.** Open Films, search for Cobalt coast and tap the matching result. The sheet closes. The status bar and five tabs remain, but the title, cover and film controls disappear. The original regression waited 10 seconds for the poster label, and a separate test waited for the selected title. Neither appeared. The app design provides a poster for this title. See [the screen after selection](FilmSearchBlank.png).

- **The film underlying the comments sheet can change.** Import the QA MP4 from Files, open its local comments, enter and save a local comment, then close the sheet. The original film title did not return within six seconds. The first run could no longer find the private film's Publish control. A second run confirmed that the same control opened the publication form before commenting. Its resulting accessibility snapshot named Kitchen dance break in the viewport and its recording ended on a blank film page.

- **Tapping Saved can open an unrelated artwork.** Using the project QA account with Vase of Flowers as its lead artwork, open Profile on the Works tab and tap the center of the visible Saved chip. The test tapped (124.8, 513.7) pt on the reference iPhone. The Your artwork screen opened with Vase of Flowers. The same outcome occurred through the accessibility button after closing Settings. Opening Drafts first allowed Saved and Liked to be selected and populated with artwork. See [the before and after screens](ProfileSavedTap.jpg).

- **An unsubmitted chat draft disappears on Back.** Open Inbox → New message → Sketch circle, enter text, verify Send becomes enabled, tap Back and reopen the same circle. The placeholder replaces the text. No send request was made. ConversationView holds composer text and the selected attachment in view state. The persisted outbox begins when the artist presses Send. The runtime check covered text.

- **Share film leaves the player on screen.** Open the playable Kitchen dance break film and tap its share action. In two runs, including one centered touch on the visible button, the system share interface did not appear. The focused test waited 12 seconds and captured the entire screen. The same simulator opened the system share interface for a gallery artwork. No external recipient was selected. See [the full-screen capture after tapping](FilmShare.jpg).

- **Erasing the only mark still enables publication.** Start a square white canvas. Its Continue button starts disabled. Select Ink pen and Rose, add a single dot, then erase that dot. The canvas pixels in the tested region match the original paper exactly. Continue opens the publication form with Publish artwork enabled. The draw-state predicate checks for any previous non-eraser mark on a visible layer. The test stopped at the enabled publication button.

- **Profile can show zero relationships while loading.** The reference screenshot of the signed-in QA artist showed zero followers and zero following although the same account had a server-confirmed mutual contact. The counts use the in-memory relationship list immediately. The authenticated contact list subsequently loaded the expected artists.

## Additional interaction findings

- Voice call and Video call in the chat action tray open device audio and camera controls. The call sheet displays the recipient's name and a hang-up button. A user can reasonably expect the recipient to have been called. The project intentionally implements local media controls and has no peer invitation or media transport. The action labels do not disclose that limitation.
- Settings offers Blocked artists. The app exposes Report and enables submission when a reason is entered, but has no list of reported content or withdrawal action. The builder skill specifies a report record and an independent undo. Only the form and cancellation were in scope on the hosted service.
- The chat list automatically scrolls to the final message on any message-count change. Reading an older message can therefore be interrupted by incoming activity. This observation comes from the view implementation. No second-party message was sent to exercise it.

## Independent checks

The app resources were checked separately from the UI. All 153 catalog assets listed in Documentation/Assets.csv matched their SHA-256 records. The design package has 21 reference screen PNGs. The seven product IDs, quantities, consumable types and US fixture prices matched WalletCatalog.swift and TataDiamonds.storekit. Info.plist passed plutil validation. Both public agreement PDFs returned HTTP 200 and matched their bundled bytes. The Terms of Service PDF was 4,773 bytes and the Privacy Policy PDF was 4,898 bytes.

A read-only catalog check confirmed that Rowan Hart had six published items and that the previous expected count of five was stale. The current artist checks use the current IDs, follow counts and card lists for Ellis Reed, Iris Bell and Rowan Hart. The hosted data also confirmed that the intended QA account has a mutual relationship with Rowan Hart and a one-way relationship with Ellis Reed.

The hosted database has an enabled check_correspondence trigger before message insertion. Its current function references follows and blocks. This was a read-only metadata check. Actual message submission, delivery, read receipt, rejection and retry were outside the approved hosted test scope.

## Coverage by feature

| Area | Exercised in this audit | Boundary or open case |
| --- | --- | --- |
| Welcome and account | Cold cover, welcome button, empty fields, email and password sign-in, returning account, switching accounts, sign-out, required consent, agreement reader, large-text link wrapping, registration offer and password confirmation screen | The hosted account creation and deletion operations were not submitted. |
| Gallery and artists | Categories, title and handle search, no-result state, work detail, peer portfolio, followers/following, artwork reaction totals, discussion excerpts and comment text entry | Public reactions, submitted comments and replies, and moderation restoration were not changed on the hosted community. |
| Films | Shared movie download and playback, advancing playback clock, full-height viewport, forward/back paging, search, poster route, private MP4 file import, playback controls, seek, mute and an on-device comment | Hosted film publication and external delivery of a share were not submitted. |
| Studio | New canvas, paper and aspect ratio, drawing a visible stroke, opacity, layer ordering, eraser selection, save, relaunch, restored pixels and tool state, draft selection and entering the publication form | No artwork was submitted to the hosted community. |
| Inbox | Mutual and one-way profiles, eligible contact list, opening direct chat and circle, group members, photo picker, attachment preview/removal, local voice/video controls, camera permission, empty search and composer draft | Actual sends, read receipts and transport retries were not exercised. The app provides local audio/video controls only. Physical camera switching requires suitable hardware. |
| Profile and Settings | Works and Drafts, author counts, successful reads in Saved and Liked via Drafts, edit profile and invalid-username validation, blocked accounts, legal links, sign-out, opening and canceling deletion | Destructive deletion and persistent profile changes were not submitted. |
| Wallet | Seven SKU rows and localized fixture prices, row selection, app checkout confirmation and cancellation, local native payment sheet, cancellation and balance, all seven completed local purchases, activity after relaunch, persisted-ledger invariants | Apple sandbox and production were not exercised. |

## Test interpretation

The initial run of the 16 standard UI cases produced nine passes and seven failures. Five of the seven subsequently passed with the intended QA identity, current catalog expectations or a separate run after the system password-saving prompt. Fourteen of those 16 cases passed on at least one run this session. The poster-selection case and Saved navigation case retained reproducible user-facing failures. The opt-in purchase-delivery case was a separate seventeenth project test. It stopped before checkout when SKTestSession returned SKInternalErrorDomain Code 3 and could not suppress the local dialogs.

Supplemental cases used the aligned QA identity while keeping the application sources unchanged. The artist-directory test checked all three current portfolios and their counts. The Studio tool check verified a brush and color selection, undo, redo, layer hiding and restoring before exposing the erased-canvas issue. The private-file test reached the film publication form and saved a local comment. Artwork sharing opened the system sharing UI. Attempting to save an invalid username showed a modal and preserved the input, while leaving the form discarded the invalid change. The delete confirmation disabled its destructive action with an empty password and was canceled.

The reporting flow was opened from a direct thread. An empty reason disabled submission, entering text enabled it, and Cancel dismissed it. The block confirmation opened. Its OS popover offered a destructive action and a dismissible backdrop. The test expected an English Cancel button and failed that selector. A separate attempt to exercise Report from a playing film timed out while XCTest was waiting for animations and hit testing. The video menu was visible in the captured screen. Submission on either path was outside scope.

The ledger test exercised the actual ledger type with temporary files in the test runner. It checked persistence and restoration of a pending intent, one credit per transaction in each environment, duplicate rejection, totals separated by environment, wrong-account rejection and failure to decode corrupted data. Receipt, storefront and payment-network behavior were exercised separately. The application and native cancellation paths on the first local pack both returned to the unchanged balance.

### Fresh local purchase result

A separate, newly installed test identity on the same iPhone used a new wallet ledger. Native Xcode checkout completed all seven tiers. Each balance check matched the prior balance plus the selected pack. Dismissing the app confirmation and the first native sheet did not credit the wallet. After actual confirmation, the test acknowledged the system success prompt. Relaunch restored the balance and the latest 63,700-Diamond activity was visible. A file read independently found seven distinct Xcode transactions for 400, 800, 2,450, 5,150, 10,800, 29,400 and 63,700 Diamonds, totaling 112,700, with zero pending intents. This run passed. The earlier interrupted installation retained a pending intent for the 400-Diamond product.

### Remaining coverage

A single QA simulator cannot establish cross-device delivery, peer audio/video or physical camera switching. StoreKit deferred approval, an injected file-write failure and Apple's sandbox and production transaction paths were not exercised. The hosted community's harmful-content handling, report withdrawal, account deletion, real publication, sends and remote read receipts were not acceptance-tested. The project explicitly requires authentication for the five tabs and local-only call previews. The builder's other example products, rooms and paid content are outside Tata's selected feature set.

## Evidence index

The ten Xcode result bundles contain 43 case executions across 31 distinct case names, including reruns. Each bundle reports zero skips. A failing combined case can include earlier assertions that passed. Run-level counts include test-driver and expectation failures as described above. The temporary evidence directory is /private/tmp/tata-feature-audit-1209.

| Run | Result bundle | Passed | Failed |
| --- | --- | ---: | ---: |
| Standard UI suite | main.xcresult | 9 | 7 |
| Existing opt-in payment driver | wallet.xcresult | 0 | 1 |
| Aligned QA identity and supplemental routes | extra.xcresult | 6 | 7 |
| Ledger and native purchase interruption | extraWallet.xcresult | 1 | 1 |
| Studio action layout recheck | review.xcresult | 1 | 0 |
| Targeted route and validation rechecks | extraRepeat.xcresult | 1 | 4 |
| Collection workaround, sharing and prior wallet | extraWalletConfirmed.xcresult | 0 | 2 |
| Seven native purchases on a fresh ledger | extraWalletFresh.xcresult | 1 | 0 |
| Visible film share control | extraShare.xcresult | 0 | 1 |
| Interrupted purchase retry | extraWalletRecovery.xcresult | 0 | 1 |
